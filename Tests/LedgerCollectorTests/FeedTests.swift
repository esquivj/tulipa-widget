import Foundation
import Testing
import TokenLedger
@testable import LedgerCollector

struct FeedTests {
    let feed = LedgerFeed(machine: "macbook", url: URL(string: "https://example.invalid/tokenwidget/ledger-macbook.jsonl")!)

    func row(_ id: String, machine: String = "macbook") -> LedgerRow {
        LedgerRow(id: id, machine: machine, source: .claudeCode, time: Timestamp.parse("2026-10-30T18:00:00.000Z")!, model: "m", tokens: TokenCounts(output: 10))
    }

    @Test func `a fetched ledger replaces the last copy only when every row parses and belongs to that Mac`() throws {
        let ledgers = FileManager.default.temporaryDirectory.appending(path: "feed-tests-\(UUID().uuidString)")
        let file = ledgers.appending(path: "ledger-macbook.jsonl")
        try LedgerFile.write([row("msg_old")], to: file)
        let lastGood = try Data(contentsOf: file)

        #expect(feed.store(Data("<html>Bad Gateway</html>\n".utf8), collected: nil, in: ledgers) == .kept("rows don't parse"))
        #expect(feed.store(try LedgerFile.encode([row("msg_new"), row("msg_mini", machine: "mini")]), collected: nil, in: ledgers) == .kept("a row belongs to mini"))
        #expect(try Data(contentsOf: file) == lastGood)

        let collected = Timestamp.parse("2026-10-30T22:15:00.000Z")!
        #expect(feed.store(try LedgerFile.encode([row("msg_new")]), collected: collected, in: ledgers) == .stored(rows: 1, collected: collected))
        #expect(try LedgerFile.read(file).map(\.id) == ["msg_new"])
        #expect(try file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate == collected)
    }

    @Test func `the collection time comes from Last-Modified, and feeds come from the hub's feeds.json`() throws {
        #expect(LedgerFeed.httpDate("Fri, 30 Oct 2026 22:15:00 GMT") == Timestamp.parse("2026-10-30T22:15:00.000Z"))
        #expect(LedgerFeed.httpDate("yesterday") == nil)

        let folder = FileManager.default.temporaryDirectory.appending(path: "feed-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "feeds.json")
        #expect(try LedgerFeed.load(file).isEmpty)
        try Data(#"{"studio": "https://example.invalid/b", "macbook": "https://example.invalid/a"}"#.utf8).write(to: file)
        #expect(try LedgerFeed.load(file).map(\.machine) == ["macbook", "studio"])
    }
}
