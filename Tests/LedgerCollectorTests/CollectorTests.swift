import Foundation
import Testing
import TokenLedger
@testable import LedgerCollector

/// A throwaway home folder holding invented log lines at the paths the collector reads.
func home(_ files: [String: [String]]) throws -> URL {
    let root = FileManager.default.temporaryDirectory.appending(path: "ledger-tests-\(UUID().uuidString)")
    for (path, lines) in files {
        let url = root.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try (lines.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }
    return root
}

func claudeLine(id: String, time: String, stop: String?, output: Int, model: String = "claude-opus-5-5") -> String {
    let stopJSON = stop.map { "\"\($0)\"" } ?? "null"
    return #"{"type":"assistant","timestamp":"\#(time)","message":{"id":"\#(id)","model":"\#(model)","stop_reason":\#(stopJSON),"content":[{"type":"text","text":"never kept"}],"usage":{"input_tokens":2,"output_tokens":\#(output),"cache_creation_input_tokens":0,"cache_read_input_tokens":380000}}}"#
}

let codexContext = #"{"type":"turn_context","timestamp":"2026-10-28T19:28:20.000Z","payload":{"model":"gpt-6-astra"}}"#
let codexRecord = #"{"type":"token_usage_record","timestamp":"2026-10-28T19:28:30.269Z","payload":{"response_id":"resp_1","usage":{"input_tokens":201412,"cached_input_tokens":0,"cache_write_input_tokens":201409,"output_tokens":281,"reasoning_output_tokens":107,"total_tokens":201693}}}"#
let codexRunningTotal = #"{"type":"event_msg","timestamp":"2026-10-28T19:28:30.577Z","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":201693}}}}"#

struct CollectorTests {
    @Test func `a response logged once per block and copied into a resumed session is one row with its final output`() throws {
        let root = try home([
            ".claude/projects/app/first.jsonl": [
                claudeLine(id: "msg_A", time: "2026-10-30T19:28:29.000Z", stop: nil, output: 12),
                claudeLine(id: "msg_A", time: "2026-10-30T19:28:30.577Z", stop: "tool_use", output: 805),
                claudeLine(id: "msg_A", time: "2026-10-30T19:28:30.577Z", stop: "tool_use", output: 805),
            ],
            ".claude/projects/app/resumed.jsonl": [
                claudeLine(id: "msg_A", time: "2026-10-30T19:28:30.577Z", stop: "tool_use", output: 805),
            ],
        ])
        let (rows, _) = try Collector(machine: "mini", home: root).collect()
        let row = try #require(rows.first)
        #expect(rows.count == 1)
        #expect(row.tokens == TokenCounts(input: 2, output: 805, cacheWrite: 0, cacheRead: 380000))
        #expect(row.time == Timestamp.parse("2026-10-30T19:28:29.000Z"))
        #expect(row.source == .claudeCode)
    }

    @Test func `a response that never logged a final line keeps its input but leaves output unmeasured`() throws {
        let root = try home([
            "Library/Application Support/Claude/local-agent-mode-sessions/s/audit.jsonl": [
                #"{"type":"assistant","_audit_timestamp":"2026-07-01T15:37:20.112Z","request_id":"r1","message":{"id":"msg_D","model":"claude-opus-4-8","stop_reason":null,"usage":{"input_tokens":5,"output_tokens":3,"cache_creation_input_tokens":100,"cache_read_input_tokens":2000}}}"#,
            ],
        ])
        let (rows, _) = try Collector(machine: "mini", home: root).collect()
        let row = try #require(rows.first)
        #expect(row.source == .claudeDesktop)
        #expect(row.tokens == TokenCounts(input: 5, output: nil, cacheWrite: 100, cacheRead: 2000))
        #expect(row.time == Timestamp.parse("2026-07-01T15:37:20.112Z"))
    }

    @Test func `synthetic messages are not responses`() throws {
        let root = try home([
            ".claude/projects/app/s.jsonl": [claudeLine(id: "msg_S", time: "2026-10-30T19:00:00.000Z", stop: "end_turn", output: 0, model: "<synthetic>")],
        ])
        let (rows, report) = try Collector(machine: "mini", home: root).collect()
        #expect(rows.isEmpty)
        #expect(report.skipped["synthetic message"] == 1)
    }

    @Test func `a codex record counts fresh input apart from cache and takes its turn's model`() throws {
        let root = try home([
            ".codex/sessions/2026/10/28/rollout-a.jsonl": [codexContext, codexRecord, codexRunningTotal],
            ".codex/sessions/2026/10/28/rollout-b.jsonl": [codexRecord],
        ])
        let (rows, _) = try Collector(machine: "mini", home: root).collect()
        let row = try #require(rows.first)
        #expect(rows.count == 1)
        #expect(row.model == "gpt-6-astra")
        #expect(row.tokens == TokenCounts(input: 3, output: 281, cacheWrite: 201409, cacheRead: 0, reasoning: 107))
    }

    @Test(.enabled(if: Collector.zstd != nil))
    func `archived codex rollouts are read and a response in both places counts once`() throws {
        let archivedOnly = #"{"type":"token_usage_record","timestamp":"2026-09-18T18:05:15.139Z","payload":{"response_id":"resp_old","usage":{"input_tokens":100,"cached_input_tokens":60,"cache_write_input_tokens":0,"output_tokens":7,"reasoning_output_tokens":2,"total_tokens":107}}}"#
        let root = try home([
            ".codex/sessions/2026/10/28/rollout-a.jsonl": [codexContext, codexRecord],
            ".codex/archived_sessions/rollout-b.jsonl": [codexContext, archivedOnly, codexRecord],
        ])
        let plain = root.appending(path: ".codex/archived_sessions/rollout-b.jsonl")
        let pack = Process()
        pack.executableURL = Collector.zstd
        pack.arguments = ["-q", "--rm", plain.path]
        try pack.run()
        pack.waitUntilExit()
        #expect(FileManager.default.fileExists(atPath: plain.path + ".zst"))
        let (rows, report) = try Collector(machine: "mini", home: root).collect()
        #expect(report.files[.codex] == 2)
        #expect(rows.map(\.id).sorted() == ["resp_1", "resp_old"])
        #expect(rows.first { $0.id == "resp_old" }?.tokens == TokenCounts(input: 40, output: 7, cacheWrite: 0, cacheRead: 60, reasoning: 2))
    }

    @Test func `rows after the cutoff are left out`() throws {
        let root = try home([
            ".claude/projects/app/s.jsonl": [
                claudeLine(id: "msg_early", time: "2026-10-30T10:00:00.000Z", stop: "end_turn", output: 1),
                claudeLine(id: "msg_late", time: "2026-10-30T12:00:00.000Z", stop: "end_turn", output: 1),
            ],
        ])
        let (rows, _) = try Collector(machine: "mini", home: root, until: Timestamp.parse("2026-10-30T11:00:00Z")).collect()
        #expect(rows.map(\.id) == ["msg_early"])
    }
}

struct LedgerFileTests {
    let rows = [
        LedgerRow(id: "b", machine: "mini", source: .codex, time: Timestamp.parse("2026-10-28T19:28:30.269Z")!, model: "gpt-6-astra", tokens: TokenCounts(input: 3, output: 281)),
        LedgerRow(id: "a", machine: "mini", source: .claudeCode, time: Timestamp.parse("2026-10-28T19:28:30.269Z")!, model: "claude-opus-5-5", tokens: TokenCounts(output: nil)),
    ]

    @Test func `the same rows encode to the same bytes in any order and read back unchanged`() throws {
        let forward = try LedgerFile.encode(rows)
        #expect(try LedgerFile.encode(rows.reversed()) == forward)
        #expect(try LedgerFile.decode(forward) == Ledger.merge(rows))
    }

    @Test func `merging is order free and running it twice changes nothing`() {
        let copy = LedgerRow(id: "a", machine: "macbook", source: .claudeCode, time: Timestamp.parse("2026-10-28T19:28:31Z")!, model: "claude-opus-5-5", tokens: TokenCounts(output: 900))
        let once = Ledger.merge(rows + [copy])
        #expect(Ledger.merge([copy] + rows) == once)
        #expect(Ledger.merge(once + once) == once)
        #expect(once.first { $0.id == "a" }?.tokens.output == 900)
    }
}
