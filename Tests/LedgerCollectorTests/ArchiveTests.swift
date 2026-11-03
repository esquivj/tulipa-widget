import Foundation
import Testing
import TokenLedger
@testable import LedgerCollector

struct ArchiveTests {
    /// The MacBook holds thousands of archived rollouts. A login job may have only 256 descriptors open, and the first
    /// collection there died at the top level with "Bad file descriptor".
    @Test(.enabled(if: Collector.zstd != nil, "needs zstd"))
    func `hundreds of compressed rollouts don't run the collector out of file descriptors`() throws {
        let count = 300
        var files: [String: [String]] = [:]
        for index in 0..<count {
            files[".codex/archived_sessions/rollout-\(index).jsonl"] = [codexContext, codexRecord.replacingOccurrences(of: "resp_1", with: "resp_\(index)")]
        }
        let root = try home(files)
        let archive = root.appending(path: ".codex/archived_sessions")
        let compress = Process()
        compress.executableURL = Collector.zstd
        compress.arguments = ["-q", "--rm"] + (try FileManager.default.contentsOfDirectory(atPath: archive.path)).map { archive.appending(path: $0).path }
        try compress.run()
        compress.waitUntilExit()
        #expect(compress.terminationStatus == 0)

        let openDescriptors = { try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count }
        let before = try openDescriptors()
        let (rows, report) = try Collector(machine: "macbook", home: root).collect()
        #expect(report.files[.codex] == count)
        #expect(rows.count == count)
        #expect(try openDescriptors() - before < 16)
    }
}
