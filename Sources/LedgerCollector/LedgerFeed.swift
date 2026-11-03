#if os(macOS)
import Foundation
import TokenLedger

/// Another Mac's ledger, which that Mac serves on the tailnet and the hub fetches before each publish. Only numbers
/// travel. A fetched ledger replaces the last copy only when every row parses and belongs to that Mac; anything else
/// keeps the last good copy, since a sleeping Mac can't answer. The copy's modification time is when that Mac collected
/// it, which the snapshot reports as its last report.
public struct LedgerFeed: Hashable, Sendable {
    public var machine: String
    public var url: URL

    public init(machine: String, url: URL) {
        self.machine = machine
        self.url = url
    }

    public enum Outcome: Hashable, Sendable {
        case stored(rows: Int, collected: Date?)
        case kept(String)
    }

    /// The hub's `feeds.json`: each Mac's name and the URL it serves its ledger at. No file means no feeds.
    public static func load(_ file: URL) throws -> [LedgerFeed] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let entries = try JSONDecoder().decode([String: URL].self, from: Data(contentsOf: file))
        return entries.map { LedgerFeed(machine: $0.key, url: $0.value) }.sorted { $0.machine < $1.machine }
    }

    public func fetch(into ledgers: URL, session: URLSession = .shared) async -> Outcome {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            return .kept("unreachable: \(error.localizedDescription)")
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            return .kept("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
        return store(data, collected: http.value(forHTTPHeaderField: "Last-Modified").flatMap(Self.httpDate), in: ledgers)
    }

    /// Writes a fetched body in place of the last copy, or leaves the last copy alone and says why.
    public func store(_ data: Data, collected: Date?, in ledgers: URL) -> Outcome {
        guard let rows = try? LedgerFile.decode(data) else { return .kept("rows don't parse") }
        if let stranger = rows.first(where: { $0.machine != machine }) {
            return .kept("a row belongs to \(stranger.machine)")
        }
        let file = ledgers.appending(path: "ledger-\(machine).jsonl")
        do {
            try LedgerFile.write(rows, to: file)
            if let collected {
                try FileManager.default.setAttributes([.modificationDate: collected], ofItemAtPath: file.path)
            }
        } catch {
            return .kept("couldn't write: \(error.localizedDescription)")
        }
        return .stored(rows: rows.count, collected: collected)
    }

    /// An HTTP date such as `Fri, 30 Oct 2026 22:15:00 GMT`, the form `Last-Modified` carries.
    static func httpDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "GMT")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: text)
    }
}
#endif
