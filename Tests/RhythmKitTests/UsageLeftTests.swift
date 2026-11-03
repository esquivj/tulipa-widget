import Foundation
import Testing
import TokenLedger
@testable import RhythmKit

struct UsageLeftTests {
    let clock = LocalClock(TimeZone(identifier: "America/Los_Angeles")!)

    /// The hub's readings on Friday Oct 30 at 10:30 PM: Claude 35% used, Codex 3%, Grok 100%.
    func snapshot(_ limits: [MeterSample]) -> WidgetSnapshot {
        var snapshot = WidgetSnapshot.sample
        snapshot.date = "2026-10-30"
        snapshot.asOf = clock.time(on: "2026-10-30", hour: 22, minute: 30)
        snapshot.days = [WidgetSnapshot.Day(date: "2026-10-30", hours: Array(repeating: .quiet, count: 24))]
        snapshot.limits = limits
        return snapshot
    }

    func weekly(_ vendor: Vendor, used: Double, resets: Date) -> MeterSample {
        MeterSample(vendor: vendor, window: "weekly", windowMinutes: 10_080, usedPercent: used, resetsAt: resets,
                    time: clock.time(on: "2026-10-30", hour: 22, minute: 25))
    }

    @Test func `each tool shows what's left and the day it resets, and a tool at 0% says when it's back`() {
        let s = snapshot([
            weekly(.anthropic, used: 35, resets: clock.time(on: "2026-11-03", hour: 17, minute: 59)),
            weekly(.openAI, used: 3, resets: clock.time(on: "2026-11-04", hour: 7)),
            weekly(.xAI, used: 100, resets: clock.time(on: "2026-11-04", hour: 8, minute: 2)),
        ])
        let rows = UsageRow.rows(snapshot: s, at: s.asOf)
        #expect(rows == [
            UsageRow(tool: .claude, state: .left(fraction: 0.65, percent: "65%", resets: "Tue")),
            UsageRow(tool: .codex, state: .left(fraction: 0.97, percent: "97%", resets: "Wed")),
            UsageRow(tool: .grok, state: .out(until: "Wed 8:02 AM", day: "Wed")),
        ])
        #expect(rows.map(\.name) == ["Claude", "Codex", "Grok"])
        #expect(UsageRow.title(snapshot: s, at: s.asOf) == "Left this week")
        #expect(rows[2].spoken == "Grok out until Wed 8:02 AM")
    }

    @Test func `a reset later today gives its time, a passed reset is a whole week, and a missing tool says so`() {
        let s = snapshot([
            weekly(.anthropic, used: 35, resets: clock.time(on: "2026-10-30", hour: 23)),
            weekly(.xAI, used: 100, resets: clock.time(on: "2026-10-30", hour: 22)),
        ])
        let rows = UsageRow.rows(snapshot: s, at: s.asOf)
        #expect(rows[0].state == .left(fraction: 0.65, percent: "65%", resets: "11 PM"))
        #expect(rows[1] == UsageRow(tool: .codex, state: .unknown))
        #expect(rows[2].state == .left(fraction: 1, percent: "100%", resets: "10 PM"))
    }

    @Test func `a tool at 0% with no reset time is out until it resets`() {
        let s = snapshot([MeterSample(vendor: .xAI, window: "weekly", windowMinutes: 10_080, usedPercent: 100, resetsAt: nil,
                                      time: clock.time(on: "2026-10-30", hour: 22, minute: 25))])
        let grok = UsageRow.rows(snapshot: s, at: s.asOf)[2]
        #expect(grok.state == .out(until: nil, day: nil))
        #expect(grok.spoken == "Grok out until it resets")
    }

    @Test func `old numbers say when they're from`() {
        let s = snapshot([weekly(.anthropic, used: 35, resets: clock.time(on: "2026-11-03", hour: 17, minute: 59))])
        #expect(UsageRow.title(snapshot: s, at: clock.time(on: "2026-10-30", hour: 23, minute: 45)) == "Left as of 10:30 PM")
        #expect(UsageRow.title(snapshot: s, at: clock.time(on: "2026-10-31", hour: 9)) == "Left as of yesterday")
    }
}
