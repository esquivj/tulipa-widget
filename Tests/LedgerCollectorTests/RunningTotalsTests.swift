import Foundation
import Testing
import TokenLedger
@testable import LedgerCollector

/// A Codex Desktop `token_count` event: the session's running totals and its last turn, as input, cached, output and
/// reasoning tokens.
func running(_ time: String, total: (Int, Int, Int, Int), last: (Int, Int, Int, Int)?) -> String {
    func usage(_ u: (Int, Int, Int, Int)) -> String {
        #"{"input_tokens":\#(u.0),"cached_input_tokens":\#(u.1),"cache_write_input_tokens":0,"output_tokens":\#(u.2),"reasoning_output_tokens":\#(u.3),"total_tokens":\#(u.0 + u.2)}"#
    }
    let lastJSON = last.map { #","last_token_usage":\#(usage($0))"# } ?? ""
    return #"{"type":"event_msg","timestamp":"\#(time)","payload":{"type":"token_count","info":{"total_token_usage":\#(usage(total))\#(lastJSON),"model_context_window":272000},"rate_limits":{"primary":{"used_percent":12.0}}}}"#
}

func desktopContext(_ model: String, at time: String) -> String {
    #"{"type":"turn_context","timestamp":"\#(time)","payload":{"model":"\#(model)"}}"#
}

struct RunningTotalsTests {
    @Test func `a rollout without records counts each rise in its running totals once, with its turn's model`() throws {
        let root = try home([
            ".codex/sessions/2026/10/30/rollout-desk.jsonl": [
                desktopContext("gpt-5.5", at: "2026-10-30T18:00:00.000Z"),
                running("2026-10-30T18:00:05.000Z", total: (1000, 400, 50, 10), last: (1000, 400, 50, 10)),
                running("2026-10-30T18:00:06.000Z", total: (1000, 400, 50, 10), last: (1000, 400, 50, 10)),
                running("2026-10-30T18:01:00.000Z", total: (2500, 1400, 80, 15), last: (1500, 1000, 30, 5)),
                desktopContext("gpt-5.4", at: "2026-10-30T18:02:00.000Z"),
                running("2026-10-30T18:02:30.000Z", total: (4000, 2000, 100, 20), last: (1500, 600, 20, 5)),
            ],
        ])
        let (rows, report) = try Collector(machine: "macbook", home: root).collect()
        #expect(rows.map(\.tokens) == [
            TokenCounts(input: 600, output: 50, cacheWrite: 0, cacheRead: 400, reasoning: 10),
            TokenCounts(input: 500, output: 30, cacheWrite: 0, cacheRead: 1000, reasoning: 5),
            TokenCounts(input: 900, output: 20, cacheWrite: 0, cacheRead: 600, reasoning: 5),
        ])
        #expect(rows.map(\.model) == ["gpt-5.5", "gpt-5.5", "gpt-5.4"])
        #expect(rows.map(\.time) == ["2026-10-30T18:00:05.000Z", "2026-10-30T18:01:00.000Z", "2026-10-30T18:02:30.000Z"].map { Timestamp.parse($0)! })
        #expect(report.skipped.isEmpty)
    }

    @Test func `a resumed session counts only what it adds`() throws {
        let root = try home([
            ".codex/sessions/2026/10/30/rollout-resumed.jsonl": [
                desktopContext("gpt-5.5", at: "2026-10-30T18:00:00.000Z"),
                running("2026-10-30T18:00:05.000Z", total: (50000, 30000, 900, 100), last: (2000, 1000, 40, 10)),
                running("2026-10-30T18:01:00.000Z", total: (52000, 31000, 960, 110), last: (2000, 1000, 60, 10)),
            ],
        ])
        let (rows, _) = try Collector(machine: "macbook", home: root).collect()
        #expect(rows.map { $0.tokens.output } == [40, 60])
    }

    @Test func `a session in the live and archived folders counts once`() throws {
        let lines = [
            desktopContext("gpt-5.5", at: "2026-10-30T18:00:00.000Z"),
            running("2026-10-30T18:00:05.000Z", total: (1000, 400, 50, 10), last: (1000, 400, 50, 10)),
            running("2026-10-30T18:01:00.000Z", total: (2500, 1400, 80, 15), last: (1500, 1000, 30, 5)),
        ]
        let root = try home([
            ".codex/sessions/2026/10/30/rollout-2026-10-30T18-00-00-abc.jsonl": lines,
            ".codex/archived_sessions/rollout-2026-10-30T18-00-00-abc.jsonl": lines,
        ])
        let (rows, report) = try Collector(machine: "macbook", home: root).collect()
        #expect(report.files[.codex] == 2)
        #expect(rows.count == 2)
        #expect(rows.map { $0.tokens.output ?? 0 }.reduce(0, +) == 80)
    }
}
