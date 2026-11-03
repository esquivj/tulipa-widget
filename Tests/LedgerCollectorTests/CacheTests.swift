import Foundation
import Testing
import TokenLedger
@testable import LedgerCollector

struct CacheTests {
    let stamp = Timestamp.parse("2026-10-30T20:00:00.000Z")!

    func scratch() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "cache-tests-\(UUID().uuidString)/collect.json")
    }

    /// Changes a file's bytes but not its size or modification time, so only a cached read still sees the old content.
    func swap(_ file: URL, _ old: String, for new: String) throws {
        let text = try String(contentsOf: file, encoding: .utf8)
        try text.replacingOccurrences(of: old, with: new).write(to: file, atomically: false, encoding: .utf8)
        try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: file.path)
    }

    @Test func `a warm cache gives the same bytes as a cold read and skips unchanged files`() throws {
        let root = try home([
            ".claude/projects/app/s.jsonl": [claudeLine(id: "msg_A", time: "2026-10-30T19:28:29.000Z", stop: "end_turn", output: 805)],
            ".codex/sessions/rollout-1.jsonl": [codexContext, codexRecord],
        ])
        let transcript = root.appending(path: ".claude/projects/app/s.jsonl")
        try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: transcript.path)
        let collector = Collector(machine: "mini", home: root, cache: scratch())

        let cold = try LedgerFile.encode(try collector.collect().rows)
        #expect(cold == (try LedgerFile.encode(try Collector(machine: "mini", home: root).collect().rows)))

        try swap(transcript, "msg_A", for: "msg_B")
        #expect(try LedgerFile.encode(try collector.collect().rows) == cold)
    }

    @Test func `a changed file is read again and a removed file's rows leave`() throws {
        let root = try home([
            ".claude/projects/app/s.jsonl": [claudeLine(id: "msg_A", time: "2026-10-30T19:28:29.000Z", stop: "end_turn", output: 805)],
            ".codex/sessions/rollout-1.jsonl": [codexContext, codexRecord],
        ])
        let collector = Collector(machine: "mini", home: root, cache: scratch())
        #expect(try collector.collect().rows.map(\.id).sorted() == ["msg_A", "resp_1"])

        let handle = try FileHandle(forWritingTo: root.appending(path: ".claude/projects/app/s.jsonl"))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((claudeLine(id: "msg_C", time: "2026-10-30T19:30:00.000Z", stop: "end_turn", output: 9) + "\n").utf8))
        try handle.close()
        try FileManager.default.removeItem(at: root.appending(path: ".codex/sessions/rollout-1.jsonl"))
        #expect(try collector.collect().rows.map(\.id).sorted() == ["msg_A", "msg_C"])
    }

    @Test func `a cache for another Mac or from another version is thrown away`() throws {
        let root = try home([
            ".claude/projects/app/s.jsonl": [claudeLine(id: "msg_A", time: "2026-10-30T19:28:29.000Z", stop: "end_turn", output: 805)],
        ])
        let transcript = root.appending(path: ".claude/projects/app/s.jsonl")
        try FileManager.default.setAttributes([.modificationDate: stamp], ofItemAtPath: transcript.path)
        let cache = scratch()
        _ = try Collector(machine: "mini", home: root, cache: cache).collect()

        try swap(transcript, "msg_A", for: "msg_B")
        #expect(try Collector(machine: "macbook", home: root, cache: cache).collect().rows.map(\.id) == ["msg_B"])

        var stored = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: cache)) as? [String: Any])
        stored["version"] = CollectorCache.currentVersion - 1
        try JSONSerialization.data(withJSONObject: stored).write(to: cache)
        try swap(transcript, "msg_B", for: "msg_A")
        #expect(try Collector(machine: "macbook", home: root, cache: cache).collect().rows.map(\.id) == ["msg_A"])
    }

    @Test func `logs untouched since the window are left out`() throws {
        let root = try home([
            ".claude/projects/app/old.jsonl": [claudeLine(id: "msg_old", time: "2026-08-01T10:00:00.000Z", stop: "end_turn", output: 5)],
            ".claude/projects/app/new.jsonl": [claudeLine(id: "msg_new", time: "2026-10-30T10:00:00.000Z", stop: "end_turn", output: 5)],
        ])
        for (name, time) in [("old", "2026-08-01T10:00:00.000Z"), ("new", "2026-10-30T10:00:00.000Z")] {
            try FileManager.default.setAttributes([.modificationDate: Timestamp.parse(time)!], ofItemAtPath: root.appending(path: ".claude/projects/app/\(name).jsonl").path)
        }
        let (rows, report) = try Collector(machine: "mini", home: root, since: Timestamp.parse("2026-09-25T00:00:00.000Z")!).collect()
        #expect(rows.map(\.id) == ["msg_new"])
        #expect(report.files[.claudeCode] == 1)
    }
}
