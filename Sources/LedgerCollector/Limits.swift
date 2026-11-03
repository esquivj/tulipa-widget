#if os(macOS)
import Foundation
import TokenLedger

/// Each tool's plan windows, read from the tool itself: Claude's from Anthropic's usage endpoint with Claude Code's own
/// sign-in, Codex's from the rate limits its session logs record on every turn, and Grok's from the Grok CLI's billing
/// method. A source that fails gives nothing, so the history keeps its last reading.
public enum Limits {
    // MARK: Claude

    /// Claude's weekly window, from the endpoint Claude Code's `/usage` reads. Claude Code keeps its sign-in in the Keychain;
    /// the token is read for this one request and never written anywhere.
    public static func claude(now: Date = .now, session: URLSession = .shared) async -> [MeterSample] {
        guard let token = claudeToken() else { return [] }
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!, timeoutInterval: 20)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return [] }
        return claudeSamples(from: data, time: now)
    }

    static func claudeToken() -> String? {
        guard let output = ChildProcess.output(of: URL(filePath: "/usr/bin/security"),
                                               ["find-generic-password", "-s", "Claude Code-credentials", "-w"], timeout: 20),
              let object = try? JSONSerialization.jsonObject(with: output) as? [String: Any],
              let oauth = object["claudeAiOauth"] as? [String: Any] else { return nil }
        return oauth["accessToken"] as? String
    }

    static func claudeSamples(from data: Data, time: Date) -> [MeterSample] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
        // The 5-hour window is no longer tracked, so only the weekly one is kept.
        return [("seven_day", 10_080)].compactMap { key, minutes in
            guard let window = object[key] as? [String: Any], let used = window["utilization"] as? Double else { return nil }
            return MeterSample(vendor: .anthropic, window: MeterSample.windowName(minutes: minutes), windowMinutes: minutes,
                               usedPercent: used, resetsAt: (window["resets_at"] as? String).flatMap(Timestamp.parse), time: time)
        }
    }

    // MARK: Codex

    /// Codex's windows as its newest session log last recorded them. Codex writes them on every turn, so the newest log
    /// holds the freshest reading, stamped with the turn's time.
    public static func codex(sessions: URL) -> [MeterSample] {
        let newest = Collector.files(under: sessions) { $0.pathExtension == "jsonl" }.max { $0.modified < $1.modified }
        guard let newest, let data = try? Data(contentsOf: newest.url) else { return [] }
        let marker = Data(#""rate_limits""#.utf8)
        for line in Lines(data).reversed() where line.range(of: marker) != nil {
            let samples = codexSamples(fromLine: line)
            if !samples.isEmpty { return samples }
        }
        return []
    }

    static func codexSamples(fromLine line: Data) -> [MeterSample] {
        guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let time = (object["timestamp"] as? String).flatMap(Timestamp.parse),
              let limits = (object["payload"] as? [String: Any])?["rate_limits"] as? [String: Any] else { return [] }
        return ["primary", "secondary"].compactMap { key in
            guard let window = limits[key] as? [String: Any], let used = window["used_percent"] as? Double,
                  let minutes = window["window_minutes"] as? Int else { return nil }
            // Newer logs give the reset as a time, older ones as seconds from the turn.
            let resets = (window["resets_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
                ?? (window["resets_in_seconds"] as? Double).map { time.addingTimeInterval($0) }
            return MeterSample(vendor: .openAI, window: MeterSample.windowName(minutes: minutes), windowMinutes: minutes,
                               usedPercent: used, resetsAt: resets, time: time)
        }
    }

    // MARK: Grok

    public static var defaultGrok: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: ".grok/bin/grok")
    }

    /// Grok's weekly window, from the Grok CLI's billing method over its own agent protocol. The CLI signs itself in.
    public static func grok(binary: URL = defaultGrok, now: Date = .now, timeout: TimeInterval = 30) -> [MeterSample] {
        guard FileManager.default.isExecutableFile(atPath: binary.path),
              let child = ChildProcess(executable: binary, arguments: ["agent", "stdio"], timeout: timeout) else { return [] }
        defer { child.stop() }
        child.send(id: 1, method: "initialize", params: [
            "protocolVersion": 1,
            "clientCapabilities": ["fs": ["readTextFile": false, "writeTextFile": false], "terminal": false],
        ])
        guard child.result(of: 1) != nil else { return [] }
        // Extension methods start with an underscore in this protocol; the CLI answers "Method not found" without it.
        child.send(id: 2, method: "_x.ai/billing", params: [:])
        guard let result = child.result(of: 2), let data = try? JSONSerialization.data(withJSONObject: result) else { return [] }
        return grokSamples(from: data, time: now)
    }

    static func grokSamples(from data: Data, time: Date) -> [MeterSample] {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let config = object["config"] as? [String: Any],
              let used = config["creditUsagePercent"] as? Double else { return [] }
        let period = config["currentPeriod"] as? [String: Any]
        let start = ((period?["start"] ?? config["billingPeriodStart"]) as? String).flatMap(Timestamp.parse)
        let end = ((period?["end"] ?? config["billingPeriodEnd"]) as? String).flatMap(Timestamp.parse)
        let minutes = start.flatMap { start in end.map { Int(($0.timeIntervalSince(start) / 60).rounded()) } } ?? 10_080
        return [MeterSample(vendor: .xAI, window: MeterSample.windowName(minutes: minutes), windowMinutes: minutes,
                            usedPercent: used, resetsAt: end, time: time)]
    }
}

/// A child process ended after `timeout` whatever happens, so a prompt nobody answers or a hung tool can't stall the hub.
/// It speaks newline-delimited JSON-RPC on its standard streams, or is simply read to the end.
final class ChildProcess: @unchecked Sendable {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var buffer = Data()

    init?(executable: URL, arguments: [String], timeout: TimeInterval) {
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        // Our copy of the output's write end would keep the pipe open after the child ends.
        try? output.fileHandleForWriting.close()
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [self] in stop() }
    }

    /// Standard output of a command run to the end, or nil if it fails or outlasts `timeout`.
    static func output(of executable: URL, _ arguments: [String], timeout: TimeInterval) -> Data? {
        guard let child = ChildProcess(executable: executable, arguments: arguments, timeout: timeout) else { return nil }
        let data = (try? child.output.fileHandleForReading.readToEnd()) ?? nil
        child.process.waitUntilExit()
        return child.process.terminationStatus == 0 ? data : nil
    }

    func send(id: Int, method: String, params: [String: Any]) {
        let payload: [String: Any] = ["jsonrpc": "2.0", "id": id, "method": method, "params": params]
        guard var data = try? JSONSerialization.data(withJSONObject: payload, options: [.withoutEscapingSlashes]) else { return }
        data.append(0x0A)
        try? input.fileHandleForWriting.write(contentsOf: data)
    }

    /// The result of the response to `id`, or nil if the child answers with an error or ends first.
    func result(of id: Int) -> Any? {
        while let line = nextLine() {
            guard let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  (message["id"] as? Int) == id else { continue }
            return message["result"]
        }
        return nil
    }

    func stop() {
        if process.isRunning { process.terminate() }
    }

    private func nextLine() -> Data? {
        while true {
            if let newline = buffer.firstIndex(of: 0x0A) {
                let line = Data(buffer[buffer.startIndex..<newline])
                buffer.removeSubrange(buffer.startIndex...newline)
                return line
            }
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty { return nil }
            buffer.append(chunk)
        }
    }
}
#endif
