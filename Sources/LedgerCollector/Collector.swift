#if os(macOS)
import Foundation
import TokenLedger

/// Reads one machine's logs into ledger rows. Only numbers come out; message text is never kept.
public struct Collector: Sendable {
    public var machine: String
    public var claudeCode: URL
    public var claudeDesktop: URL
    public var codex: URL
    /// Codex moves old rollouts here, compressed with zstd. On the mini one archive held more responses than every live
    /// rollout together.
    public var codexArchive: URL
    /// Rows after this time are dropped, so two runs over a live log can be compared byte for byte.
    public var until: Date?
    /// Files untouched since this time are skipped, since a file holds no response newer than its last change. The widget
    /// reads 30 days, so the hub and the feeds collect only the logs touched in the last 35.
    public var since: Date?
    /// Where each file's yield is kept between runs, so an unchanged file isn't read again. Nil reads every file.
    public var cache: URL?

    public init(machine: String, home: URL = FileManager.default.homeDirectoryForCurrentUser, until: Date? = nil, since: Date? = nil, cache: URL? = nil) {
        self.machine = machine
        self.claudeCode = home.appending(path: ".claude/projects")
        self.claudeDesktop = home.appending(path: "Library/Application Support/Claude/local-agent-mode-sessions")
        self.codex = home.appending(path: ".codex/sessions")
        self.codexArchive = home.appending(path: ".codex/archived_sessions")
        self.until = until
        self.since = since
        self.cache = cache
    }

    public struct Report: Sendable {
        public var files: [Source: Int] = [:]
        public var rows: [Source: Int] = [:]
        public var skipped: [String: Int] = [:]
    }

    public func collect() throws -> (rows: [LedgerRow], report: Report) {
        var report = Report()
        let decoder = JSONDecoder()
        let previous = cache.flatMap { CollectorCache.load($0, machine: machine) }
        var next = CollectorCache(machine: machine)

        var readings: [String: [ClaudeLog.Reading]] = [:]
        for (source, root) in [(Source.claudeCode, claudeCode), (.claudeDesktop, claudeDesktop)] {
            let files = Self.files(under: root, since: since) { $0.pathExtension == "jsonl" }
            report.files[source] = files.count
            for file in files {
                let entry = try previous?.entry(for: file) ?? Self.claudeEntry(of: file, source: source, decoder: decoder)
                next.files[file.url.path] = entry
                report.skipped.merge(entry.skipped, uniquingKeysWith: +)
                for reading in entry.readings {
                    if let until, reading.time > until { continue }
                    readings[reading.id, default: []].append(reading)
                }
            }
        }
        var rows = readings.values.map { ClaudeLog.row(from: $0, machine: machine) }

        let isRollout = { (url: URL) in url.lastPathComponent.hasPrefix("rollout-") && ["jsonl", "zst"].contains(url.pathExtension) }
        let rollouts = Self.files(under: codex, since: since, matching: isRollout) + Self.files(under: codexArchive, since: since, matching: isRollout)
        report.files[.codex] = rollouts.count
        for file in rollouts {
            var entry = previous?.entry(for: file)
            if entry == nil {
                guard let data = try Self.contents(of: file.url) else {
                    report.skipped["archived rollout, no zstd to open it", default: 0] += 1
                    continue
                }
                let parsed = CodexLog.rows(in: data, machine: machine, session: Self.session(of: file.url), decoder: decoder)
                entry = CollectorCache.Entry(size: file.size, modified: file.modified, rows: parsed.rows,
                                             skipped: parsed.unreadable > 0 ? [ClaudeLog.Skip.unreadable.rawValue: parsed.unreadable] : [:])
            }
            guard let entry else { continue }
            next.files[file.url.path] = entry
            report.skipped.merge(entry.skipped, uniquingKeysWith: +)
            rows += entry.rows.filter { until == nil || $0.time <= until! }
        }

        let merged = Ledger.merge(rows)
        for row in merged { report.rows[row.source, default: 0] += 1 }
        if let cache { try? next.save(to: cache) }
        return (merged, report)
    }

    /// A rollout's session, the same for its live and archived copies: its file name without `rollout-` and extensions.
    static func session(of file: URL) -> String {
        var name = file.lastPathComponent
        for suffix in [".zst", ".jsonl"] where name.hasSuffix(suffix) {
            name.removeLast(suffix.count)
        }
        return name.hasPrefix("rollout-") ? String(name.dropFirst("rollout-".count)) : name
    }

    /// One Claude transcript's readings, and the lines it skipped and why.
    static func claudeEntry(of file: LogFile, source: Source, decoder: JSONDecoder) throws -> CollectorCache.Entry {
        var entry = CollectorCache.Entry(size: file.size, modified: file.modified)
        let data = try Data(contentsOf: file.url, options: .mappedIfSafe)
        for bytes in Lines(data) where bytes.range(of: ClaudeLog.marker) != nil {
            switch ClaudeLog.reading(from: bytes, source: source, decoder: decoder) {
            case .success(let reading): entry.readings.append(reading)
            case .failure(let skip): entry.skipped[skip.reason.rawValue, default: 0] += 1
            }
        }
        return entry
    }

    /// A file's bytes, unpacking `.zst` with the zstd tool. Nil when the file is compressed and no zstd is installed.
    /// Each unpack closes its pipe and drains its own autorelease pool. Otherwise every file leaves a descriptor (and its
    /// bytes) behind until the process ends, and a Mac with thousands of archived rollouts runs out of descriptors.
    static func contents(of file: URL) throws -> Data? {
        guard file.pathExtension == "zst" else { return try Data(contentsOf: file, options: .mappedIfSafe) }
        guard let tool = zstd else { return nil }
        return try autoreleasepool {
            let process = Process()
            process.executableURL = tool
            process.arguments = ["-dcq", file.path]
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            let reader = pipe.fileHandleForReading
            let data = reader.readDataToEndOfFile()
            try reader.close()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: file.path]) }
            return data
        }
    }

    static let zstd: URL? = ["/opt/homebrew/bin/zstd", "/usr/local/bin/zstd", "/usr/bin/zstd"]
        .first { FileManager.default.isExecutableFile(atPath: $0) }
        .map { URL(filePath: $0) }

    /// The files under `root` that `keep` accepts, sorted by path, leaving out any untouched since `since`.
    static func files(under root: URL, since: Date? = nil, matching keep: (URL) -> Bool) -> [LogFile] {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        guard let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys)) else { return [] }
        return walker.compactMap { $0 as? URL }.filter(keep).compactMap { url -> LogFile? in
            guard let values = try? url.resourceValues(forKeys: keys), let size = values.fileSize,
                  let modified = values.contentModificationDate else { return nil }
            if let since, modified < since { return nil }
            return LogFile(url: url, size: size, modified: modified)
        }.sorted { $0.url.path < $1.url.path }
    }
}
#endif
