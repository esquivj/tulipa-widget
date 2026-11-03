import Foundation
import Testing
import TokenLedger
@testable import LedgerCollector

struct LimitsTests {
    let now = Timestamp.parse("2026-10-31T03:20:00.000Z")!

    @Test func `Claude's weekly window comes from seven_day, with six-digit fractions and offsets, and no 5-hour one`() {
        let body = #"{"five_hour":{"utilization":35.0,"resets_at":"2026-10-31T04:50:00.168087+00:00"},"seven_day":{"utilization":29,"resets_at":"2026-11-04T01:00:00.168115+00:00"},"seven_day_opus":null,"extra_usage":{"is_enabled":false}}"#
        let samples = Limits.claudeSamples(from: Data(body.utf8), time: now)
        #expect(samples.map(\.window) == ["weekly"])
        #expect(samples.map(\.usedPercent) == [29])
        #expect(samples.map(\.windowMinutes) == [10_080])
        #expect(samples[0].resetsAt == Timestamp.parse("2026-11-04T01:00:00.168115+00:00"))
        #expect(samples.allSatisfy { $0.vendor == .anthropic && $0.time == now })
        #expect(Limits.claudeSamples(from: Data("not json".utf8), time: now).isEmpty)
    }

    @Test func `Codex's windows come from the rate limits a turn records, stamped with the turn's time`() {
        let line = #"{"timestamp":"2026-10-30T20:09:38.031Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"limit_id":"codex","primary":{"used_percent":3.0,"window_minutes":10080,"resets_at":1793800853},"secondary":null,"plan_type":"prolite"}}}"#
        let samples = Limits.codexSamples(fromLine: Data(line.utf8))
        #expect(samples == [MeterSample(vendor: .openAI, window: "weekly", windowMinutes: 10_080, usedPercent: 3,
                                        resetsAt: Date(timeIntervalSince1970: 1_793_800_853), time: Timestamp.parse("2026-10-30T20:09:38.031Z")!)])
        let older = #"{"timestamp":"2026-09-01T10:00:00.000Z","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":40,"window_minutes":300,"resets_in_seconds":600},"secondary":{"used_percent":12,"window_minutes":10080,"resets_in_seconds":86400}}}}"#
        let both = Limits.codexSamples(fromLine: Data(older.utf8))
        #expect(both.map(\.window) == ["session", "weekly"])
        #expect(both[0].resetsAt == Timestamp.parse("2026-09-01T10:10:00.000Z"))
    }

    @Test func `Codex's reading is the last one in its newest log`() throws {
        let sessions = FileManager.default.temporaryDirectory.appending(path: "limits-\(UUID().uuidString)/2026/10/30")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        let reading = { (time: String, used: Int) in
            #"{"timestamp":"\#(time)","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":\#(used),"window_minutes":10080,"resets_at":1793800853}}}}"#
        }
        let older = sessions.appending(path: "rollout-a.jsonl")
        try Data((reading("2026-10-30T18:00:00.000Z", 50) + "\n").utf8).write(to: older)
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: older.path)
        let newer = sessions.appending(path: "rollout-b.jsonl")
        let lines = [reading("2026-10-30T19:00:00.000Z", 2), #"{"type":"turn_context"}"#, reading("2026-10-30T20:00:00.000Z", 3), #"{"type":"response_item"}"#]
        try Data(lines.joined(separator: "\n").utf8).write(to: newer)

        let samples = Limits.codex(sessions: sessions.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent())
        #expect(samples.map(\.usedPercent) == [3])
        #expect(samples.first?.time == Timestamp.parse("2026-10-30T20:00:00.000Z"))
    }

    @Test func `Grok's window comes from its billing period`() {
        let result = #"{"config":{"creditUsagePercent":98.0,"currentPeriod":{"type":"USAGE_PERIOD_TYPE_WEEKLY","start":"2026-10-28T15:02:42.209+00:00","end":"2026-11-04T15:02:42.209+00:00"},"prepaidBalance":{"val":0}},"subscription_tier":"SuperGrok Plus"}"#
        let samples = Limits.grokSamples(from: Data(result.utf8), time: now)
        #expect(samples == [MeterSample(vendor: .xAI, window: "weekly", windowMinutes: 10_080, usedPercent: 98,
                                        resetsAt: Timestamp.parse("2026-11-04T15:02:42.209Z"), time: now)])
        #expect(Limits.grokSamples(from: Data(#"{"config":{}}"#.utf8), time: now).isEmpty)
    }

    @Test func `a Grok binary that isn't there reads nothing, quickly`() {
        #expect(Limits.grok(binary: URL(filePath: "/nonexistent/grok"), now: now).isEmpty)
    }

    @Test func `the history keeps 35 days in time order and drops repeats`() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "meters-\(UUID().uuidString).jsonl")
        let sample = { (time: String, used: Double) in
            MeterSample(vendor: .xAI, window: "weekly", windowMinutes: 10_080, usedPercent: used, resetsAt: nil, time: Timestamp.parse(time)!)
        }
        try MeterHistory.append([sample("2026-09-20T10:00:00.000Z", 10), sample("2026-10-30T10:00:00.000Z", 50)], to: file,
                                keepingSince: Timestamp.parse("2026-09-01T00:00:00.000Z")!)
        try MeterHistory.append([sample("2026-10-30T10:00:00.000Z", 50), sample("2026-10-30T09:00:00.000Z", 48)], to: file,
                                keepingSince: Timestamp.parse("2026-09-25T00:00:00.000Z")!)
        #expect(MeterHistory.read(file).map(\.usedPercent) == [48, 50])
        #expect(MeterHistory.read(file.appending(path: "missing")).isEmpty)
    }
}
