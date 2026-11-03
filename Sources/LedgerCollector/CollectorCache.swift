#if os(macOS)
import Foundation
import TokenLedger

/// What each log file yielded on the last run, so a file that keeps its size and modification time isn't read again.
/// Archived rollouts never change, and reading all of them on the MacBook took hours. Holds only numbers, like the ledger.
struct CollectorCache: Codable {
    /// Bump whenever parsing changes what a file yields; a cache from another version is thrown away.
    static let currentVersion = 2

    struct Entry: Codable {
        var size: Int
        var modified: Date
        var readings: [ClaudeLog.Reading] = []
        var rows: [LedgerRow] = []
        var skipped: [String: Int] = [:]
    }

    var version = Self.currentVersion
    var machine: String
    var files: [String: Entry] = [:]

    init(machine: String) {
        self.machine = machine
    }

    /// The cache at `url`, unless it's missing, unreadable, from another version or for another machine.
    static func load(_ url: URL, machine: String) -> CollectorCache? {
        guard let data = try? Data(contentsOf: url), let cache = try? JSONDecoder().decode(Self.self, from: data),
              cache.version == currentVersion, cache.machine == machine else { return nil }
        return cache
    }

    func entry(for file: LogFile) -> Entry? {
        guard let entry = files[file.url.path], entry.size == file.size, entry.modified == file.modified else { return nil }
        return entry
    }

    /// Writes beside the target and renames into place. The default date strategy keeps every time exact, so cached and
    /// fresh readings merge into the same rows.
    func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        try JSONEncoder().encode(self).write(to: temp)
        _ = try FileManager.default.replaceItemAt(url, withItemAt: temp)
    }
}

/// A log file, with the size and modification time that key its cache entry.
struct LogFile {
    let url: URL
    let size: Int
    let modified: Date
}
#endif
