import Foundation
import Testing
@testable import TokenLedger

struct NumbersTests {
    let pacific = TimeZone(identifier: "America/Los_Angeles")!

    @Test func `evening work in california stays on its local day`() {
        let clock = LocalClock(pacific)
        let late = clock.dayAndHour(Timestamp.parse("2026-10-30T06:30:00Z")!)
        #expect(late.date == "2026-10-29" && late.hour == 23)
        let winter = clock.dayAndHour(Timestamp.parse("2026-12-01T07:30:00Z")!)
        #expect(winter.date == "2026-11-30" && winter.hour == 23)
    }

    @Test func `a summary counts unmeasured output apart and splits days by source`() {
        let rows = [
            LedgerRow(id: "a", machine: "mini", source: .claudeCode, time: Timestamp.parse("2026-10-30T06:30:00Z")!, model: "claude-opus-5-5", tokens: TokenCounts(input: 2, output: 10, cacheRead: 100)),
            LedgerRow(id: "b", machine: "mini", source: .claudeDesktop, time: Timestamp.parse("2026-10-30T18:00:00Z")!, model: "claude-opus-4-8", tokens: TokenCounts(input: 1, output: nil)),
            LedgerRow(id: "c", machine: "macbook", source: .codex, time: Timestamp.parse("2026-10-30T18:10:00Z")!, model: "gpt-6-astra", tokens: TokenCounts(input: 5, output: 7, reasoning: 3)),
        ]
        let summary = Summary(rows: rows, meter: [], timeZone: pacific)
        #expect(summary.days.map(\.date) == ["2026-10-29", "2026-10-30"])
        #expect(summary.days[1].sources["claude-desktop"]?.outputUnmeasured == 1)
        #expect(summary.days[1].sources["codex"]?.reasoning == 3)
        #expect(summary.machines.map(\.name) == ["macbook", "mini"])
        #expect(summary.hours.first { $0.date == "2026-10-30" && $0.hour == 11 }?.vendors["openai"]?.requests == 1)
    }

    @Test func `a series shifted by seven hours is found at lag seven`() {
        let base = (0..<200).map { Double(($0 * 37) % 23) }
        let shifted = (0..<200).map { base[($0 + 7) % 200] }
        #expect(Alignment.bestLag(shifted, base, lags: -12...12).lag == -7)
        #expect(Alignment.bestLag(base, base, lags: -12...12).lag == 0)
    }
}
