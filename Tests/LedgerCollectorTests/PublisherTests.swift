import Foundation
import Testing
import TokenLedger
@testable import LedgerCollector

struct PublisherTests {
    let pacific = TimeZone(identifier: "America/Los_Angeles")!

    @Test func `publishing merges the other Mac's ledger, names a silent one, and repeats byte for byte`() throws {
        let root = try home([
            ".claude/projects/app/s.jsonl": [claudeLine(id: "msg_mini", time: "2026-10-29T18:10:00.000Z", stop: "end_turn", output: 700)],
        ])
        let ledgers = root.appending(path: "ledgers")
        let publish = root.appending(path: "public")
        try LedgerFile.write([
            LedgerRow(id: "msg_book", machine: "macbook", source: .claudeCode, time: Timestamp.parse("2026-10-29T18:20:00.000Z")!, model: "m", tokens: TokenCounts(output: 300)),
        ], to: ledgers.appending(path: "ledger-macbook.jsonl"))
        let publisher = Publisher(
            collector: Collector(machine: "mini", home: root), ledgers: ledgers, publish: publish,
            expectedMachines: ["mini", "studio"], timeZone: pacific, history: root.appending(path: "meters.jsonl")
        )
        let asOf = Timestamp.parse("2026-10-30T04:00:00.000Z")!
        let snapshot = try publisher.run(asOf: asOf)
        let first = try Data(contentsOf: publish.appending(path: "snapshot.json"))

        #expect(snapshot.date == "2026-10-29")
        // The mini's response: 2 input, 700 output and 380,000 cache reads; the MacBook's: 300 output.
        #expect(snapshot.today.hours[11].claude == 381_002)
        #expect(snapshot.machines.map(\.name) == ["macbook", "mini", "studio"])
        #expect(snapshot.silentMachines(clock: LocalClock(pacific)) == ["studio"])
        #expect(try LedgerJSON.decoder().decode(WidgetSnapshot.self, from: first) == snapshot)

        try publisher.run(asOf: asOf)
        #expect(try Data(contentsOf: publish.appending(path: "snapshot.json")) == first)
    }

    @Test func `a Mac that collected today has reported today, even with no requests`() throws {
        let root = try home([
            ".claude/projects/app/s.jsonl": [claudeLine(id: "msg_mini", time: "2026-10-30T18:10:00.000Z", stop: "end_turn", output: 700)],
        ])
        let ledgers = root.appending(path: "ledgers")
        let book = ledgers.appending(path: "ledger-macbook.jsonl")
        try LedgerFile.write([
            LedgerRow(id: "msg_book", machine: "macbook", source: .claudeCode, time: Timestamp.parse("2026-10-29T18:20:00.000Z")!, model: "m", tokens: TokenCounts(output: 300)),
        ], to: book)
        let collected = Timestamp.parse("2026-10-30T17:00:00.000Z")!
        try FileManager.default.setAttributes([.modificationDate: collected], ofItemAtPath: book.path)
        let publisher = Publisher(
            collector: Collector(machine: "mini", home: root), ledgers: ledgers, publish: root.appending(path: "public"),
            expectedMachines: ["macbook", "mini"], timeZone: pacific, history: root.appending(path: "meters.jsonl")
        )
        let asOf = Timestamp.parse("2026-10-30T19:00:00.000Z")!
        let snapshot = try publisher.run(asOf: asOf)

        #expect(snapshot.machines.map(\.lastReport) == [collected, asOf])
        #expect(snapshot.silentMachines(clock: LocalClock(pacific)).isEmpty)
    }
}
