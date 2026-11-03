import Foundation
import Testing
@testable import TokenLedger

struct SnapshotTests {
    let pacific = TimeZone(identifier: "America/Los_Angeles")!

    @Test(arguments: [
        (0, "0"), (950, "950"), (1_000, "1.0K"), (9_960, "10K"), (61_400, "61K"), (999_499, "999K"), (999_950, "1.0M"),
        (2_340_000, "2.3M"), (303_400_000, "303M"), (999_600_000, "1.0B"), (1_146_000_000, "1.1B"), (11_400_000_000, "11B"),
    ])
    func `token counts read short, one decimal below ten of a unit and never 1000K`(tokens: Int, text: String) {
        #expect(TokenCount.short(tokens) == text)
    }

    @Test(arguments: [
        (0, 0, "quiet"), (1_000, 0, "all Claude"), (1_000, 4, "all Claude"), (994, 6, "99% Claude"), (420, 580, "58% Codex"),
        (500, 500, "50% Codex"), (4, 996, "all Codex"),
    ])
    func `the share says in words who did the day's work`(claude: Int, codex: Int, text: String) {
        let day = WidgetSnapshot.Day(date: "2026-10-30", hours: [WidgetSnapshot.Hour(claude: claude, codex: codex)] + Array(repeating: .quiet, count: 23))
        #expect(day.share == text)
    }

    @Test func `an hour belongs to whoever did more of it, and a tie goes to Claude`() {
        #expect(WidgetSnapshot.Hour(claude: 10, codex: 11).brand == .codex)
        #expect(WidgetSnapshot.Hour(claude: 10, codex: 10).brand == .claude)
    }

    @Test func `days ending on a date cross the end of daylight saving once each`() {
        let clock = LocalClock(pacific)
        #expect(clock.days(endingAt: "2026-11-03", count: 4) == ["2026-10-31", "2026-11-01", "2026-11-02", "2026-11-03"])
    }

    /// Two days of rows: on the 29th Claude's 11 AM, Claude and Codex at 6 PM, and two weekly readings; on the 27th
    /// one Claude hour at 9 AM.
    func summary() -> Summary {
        let clock = LocalClock(pacific)
        let rows = [
            LedgerRow(id: "a", machine: "mini", source: .claudeCode, time: clock.time(on: "2026-10-29", hour: 11, minute: 5), model: "m",
                      tokens: TokenCounts(input: 10, output: 900, cacheWrite: 90, cacheRead: 9_000)),
            LedgerRow(id: "b", machine: "mini", source: .claudeCode, time: clock.time(on: "2026-10-29", hour: 18, minute: 30), model: "m", tokens: TokenCounts(output: 4_000)),
            LedgerRow(id: "c", machine: "mini", source: .codex, time: clock.time(on: "2026-10-29", hour: 18, minute: 40), model: "x",
                      tokens: TokenCounts(input: 1_000, output: 50, cacheRead: 5_000)),
            LedgerRow(id: "d", machine: "mini", source: .claudeCode, time: clock.time(on: "2026-10-27", hour: 9), model: "m", tokens: TokenCounts(output: 2_000)),
        ]
        let meter = [
            MeterSample(vendor: .anthropic, window: "weekly", windowMinutes: 10_080, usedPercent: 40, resetsAt: clock.time(on: "2026-11-02", hour: 18), time: clock.time(on: "2026-10-29", hour: 10)),
            MeterSample(vendor: .anthropic, window: "weekly", windowMinutes: 10_080, usedPercent: 88, resetsAt: clock.time(on: "2026-11-02", hour: 18), time: clock.time(on: "2026-10-29", hour: 19)),
            // A 5-hour reading, from before the window went away, is never kept.
            MeterSample(vendor: .anthropic, window: "session", windowMinutes: 300, usedPercent: 99, resetsAt: clock.time(on: "2026-10-29", hour: 22), time: clock.time(on: "2026-10-29", hour: 20)),
        ]
        return Summary(rows: rows, meter: meter, timeZone: pacific)
    }

    @Test func `a snapshot counts every token by brand, scales to the month, and names a silent machine`() {
        let clock = LocalClock(pacific)
        let snapshot = WidgetSnapshot(summary: summary(), day: "2026-10-29", asOf: clock.time(on: "2026-10-29", hour: 21), expectedMachines: ["mini", "macbook"])

        #expect(snapshot.today.hours[11] == WidgetSnapshot.Hour(claude: 10_000, codex: 0))
        #expect(snapshot.today.hours[18] == WidgetSnapshot.Hour(claude: 4_000, codex: 6_050))
        #expect(snapshot.today.hours[18].brand == .codex)
        #expect(snapshot.today.total == 20_050)
        #expect(snapshot.today.share == "70% Claude")
        #expect(snapshot.today.peakHour == 18)
        #expect(snapshot.days.map(\.date) == ["2026-10-23", "2026-10-24", "2026-10-25", "2026-10-26", "2026-10-27", "2026-10-28", "2026-10-29"])
        #expect(snapshot.days[4].hours[9].claude == 2_000)
        // The month's active hours are 2,000, 10,000 and 10,050 tokens.
        #expect(snapshot.fullPetal == 10_000)
        #expect(snapshot.heatCuts == [2_000, 2_000, 10_000, 10_000, 10_000])
        #expect([0, 2_000, 10_000, 10_050].map(snapshot.level) == [0, 1, 3, 6])
        #expect(snapshot.typicalDay[9] == 2_000)
        #expect(snapshot.typicalDay[11] == 0)
        #expect(snapshot.limits.map(\.window) == ["weekly"])
        #expect(snapshot.limits.first?.usedPercent == 88)
        #expect(snapshot.silentMachines(clock: clock) == ["macbook"])
    }

    @Test func `limits keep each window's newest reading, and Grok's rises fill its hours across a reset`() {
        let clock = LocalClock(pacific)
        let grok = { (hour: Int, minute: Int, used: Double, resets: String) in
            MeterSample(vendor: .xAI, window: "weekly", windowMinutes: 10_080, usedPercent: used, resetsAt: Timestamp.parse(resets),
                        time: clock.time(on: "2026-10-29", hour: hour, minute: minute))
        }
        var meter = summary().meter
        meter += [
            grok(9, 0, 50, "2026-10-30T15:00:00Z"), grok(9, 30, 52, "2026-10-30T15:00:00Z"), grok(10, 15, 55, "2026-10-30T15:00:00Z"),
            grok(10, 45, 55, "2026-10-30T15:00:00Z"),
            // The week reset between these two, so the later reading's 3% is all new.
            grok(11, 10, 3, "2026-11-06T15:00:00Z"),
            grok(22, 0, 9, "2026-11-06T15:00:00Z"),
        ]
        let rows = [LedgerRow(id: "a", machine: "mini", source: .claudeCode, time: clock.time(on: "2026-10-29", hour: 11), model: "m", tokens: TokenCounts(output: 900))]
        let summary = Summary(rows: rows, meter: meter, timeZone: pacific)
        let snapshot = WidgetSnapshot(summary: summary, day: "2026-10-29", asOf: clock.time(on: "2026-10-29", hour: 21), expectedMachines: ["mini"])

        #expect(snapshot.today.grok[9] == 2)
        #expect(snapshot.today.grok[10] == 3)
        #expect(snapshot.today.grok[11] == 3)
        // A reading after asOf doesn't count yet, and days before the first reading weren't measured.
        #expect(snapshot.today.grok[22] == 0)
        #expect(snapshot.days[5].grok.isEmpty)
        #expect(snapshot.limits.map { "\($0.vendor.rawValue) \($0.window) \(Int($0.usedPercent))" } == ["anthropic weekly 88", "xai weekly 3"])
        #expect(snapshot.limits.last?.percentLeft(at: snapshot.asOf) == 97)
        #expect(snapshot.limits.first?.percentLeft(at: clock.time(on: "2026-11-03", hour: 9)) == 100)
    }
}
