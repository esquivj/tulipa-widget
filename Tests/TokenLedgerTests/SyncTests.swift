import Foundation
import Testing
@testable import TokenLedger

struct SyncTests {
    let mini = [
        LedgerRow(id: "msg_A", machine: "mini", source: .claudeCode, time: Timestamp.parse("2026-10-30T10:00:00Z")!, model: "claude-opus-5-5", tokens: TokenCounts(input: 2, output: nil, cacheRead: 100)),
        LedgerRow(id: "msg_B", machine: "mini", source: .claudeCode, time: Timestamp.parse("2026-10-30T11:00:00Z")!, model: "claude-opus-5-5", tokens: TokenCounts(input: 1, output: 40)),
    ]
    let macbook = [
        LedgerRow(id: "msg_C", machine: "macbook", source: .codex, time: Timestamp.parse("2026-10-29T09:00:00Z")!, model: "gpt-6-astra", tokens: TokenCounts(input: 5, output: 9, reasoning: 2)),
        LedgerRow(id: "msg_A", machine: "macbook", source: .claudeCode, time: Timestamp.parse("2026-10-30T10:00:00Z")!, model: "claude-opus-5-5", tokens: TokenCounts(input: 2, output: 700, cacheRead: 100)),
    ]

    @Test func `machine files merge to the same bytes in any order and a late upload changes nothing the second time`() throws {
        let miniFirst = try LedgerFile.encode(mini + macbook)
        #expect(try LedgerFile.encode(macbook + mini) == miniFirst)
        let merged = try LedgerFile.decode(miniFirst)
        #expect(try LedgerFile.encode(merged + macbook) == miniFirst)
        #expect(merged.count == 3)
        #expect(merged.first { $0.id == "msg_A" }?.tokens.output == 700)
    }
}
