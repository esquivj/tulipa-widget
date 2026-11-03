#if os(macOS)
import Foundation
import TokenLedger

/// The hub step on the mini: this Mac's ledger, merged with any other Mac's ledger in `ledgers`, plus each tool's plan
/// readings in `history`, becomes today's snapshot in `publish`, the folder Tailscale serves to the tailnet.
public struct Publisher: Sendable {
    public var collector: Collector
    /// Machine ledgers, one `ledger-<machine>.jsonl` each. This Mac writes its own; other Macs' are fetched here from
    /// their feeds, and each file's modification time is when that Mac collected it.
    public var ledgers: URL
    public var publish: URL
    /// Macs that should be reporting, so a silent one is named instead of vanishing.
    public var expectedMachines: [String]
    public var timeZone: TimeZone
    /// The hub's own plan readings (`MeterHistory`).
    public var history: URL
    public var feeds: [LedgerFeed]

    public init(collector: Collector, ledgers: URL, publish: URL, expectedMachines: [String], timeZone: TimeZone,
                history: URL = Publisher.defaultFolder.appending(path: "meters.jsonl"), feeds: [LedgerFeed] = []) {
        self.collector = collector
        self.ledgers = ledgers
        self.publish = publish
        self.expectedMachines = expectedMachines
        self.timeZone = timeZone
        self.history = history
        self.feeds = feeds
    }

    public static var defaultFolder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/TokenWidget")
    }

    /// Fetches every other Mac's served ledger into `ledgers`. A feed that fails keeps its last good copy.
    public func fetchFeeds(session: URLSession = .shared) async -> [(machine: String, outcome: LedgerFeed.Outcome)] {
        var outcomes: [(machine: String, outcome: LedgerFeed.Outcome)] = []
        for feed in feeds {
            outcomes.append((feed.machine, await feed.fetch(into: ledgers, session: session)))
        }
        return outcomes
    }

    /// Reads each tool's plan windows now and adds them to the history, which keeps the last reading of a source that
    /// fails. Returns what was read.
    public func readLimits(now: Date = .now, grok: URL = Limits.defaultGrok) async -> [MeterSample] {
        let samples = await Limits.claude(now: now) + Limits.codex(sessions: collector.codex) + Limits.grok(binary: grok, now: now)
        try? MeterHistory.append(samples, to: history, keepingSince: now.addingTimeInterval(-35 * 86_400))
        return samples
    }

    @discardableResult
    public func run(asOf: Date = .now) throws -> WidgetSnapshot {
        let (rows, _) = try collector.collect()
        try LedgerFile.write(rows, to: ledgers.appending(path: "ledger-\(collector.machine).jsonl"))
        let others = ((try? FileManager.default.contentsOfDirectory(at: ledgers, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("ledger-") && $0.pathExtension == "jsonl" && $0.lastPathComponent != "ledger-\(collector.machine).jsonl" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var reports = [collector.machine: asOf]
        for file in others {
            let name = String(file.deletingPathExtension().lastPathComponent.dropFirst("ledger-".count))
            // To the millisecond, as the snapshot carries it, so the published file reads back equal.
            reports[name] = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)
                .flatMap { Timestamp.parse(Timestamp.format($0)) }
        }
        let merged = Ledger.merge(rows + others.flatMap { (try? LedgerFile.read($0)) ?? [] })
        let summary = Summary(rows: merged, meter: MeterHistory.read(history), timeZone: timeZone)
        let machines = Set(expectedMachines + summary.machines.map(\.name))
        let snapshot = WidgetSnapshot(summary: summary, day: LocalClock(timeZone).dayAndHour(asOf).date, asOf: asOf, expectedMachines: Array(machines), reports: reports)
        try FileManager.default.createDirectory(at: publish, withIntermediateDirectories: true)
        try LedgerJSON.encoder().encode(snapshot).write(to: publish.appending(path: "snapshot.json"), options: .atomic)
        return snapshot
    }
}
#endif
