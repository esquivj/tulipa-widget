import Foundation
import TokenLedger

extension WidgetSnapshot {
    /// An invented week for previews and the widget's placeholder. Real numbers never ship in the app.
    public static let sample: WidgetSnapshot = {
        let clock = LocalClock(TimeZone(identifier: "America/Los_Angeles")!)
        let million = 1_000_000
        // Claude through the day, with Codex taking the middle of the afternoon.
        let claude = [0, 0, 0, 0, 0, 0, 0, 0, 18, 45, 80, 120, 70, 15, 30, 85, 130, 110, 60, 75, 95, 40, 6, 0]
        let codex = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 20, 60, 95, 20, 0, 0, 0, 0, 0, 0, 0]
        let typical = [0, 0, 0, 0, 0, 0, 0, 2, 12, 35, 60, 75, 55, 25, 40, 70, 85, 75, 45, 50, 60, 30, 8, 1]
        let days = clock.days(endingAt: "2026-10-14", count: 7)
        // Earlier days repeat today's shape at other strengths, each missing a different stretch of hours.
        let strength = [3, 1, 4, 2, 5, 3, 4]
        return WidgetSnapshot(
            date: "2026-10-14",
            timeZone: "America/Los_Angeles",
            asOf: clock.time(on: "2026-10-14", hour: 21),
            days: days.enumerated().map { index, date in
                Day(date: date, hours: (0..<24).map { hour in
                    let resting = index < 6 && (hour + index * 3) % 7 == 0
                    return resting ? .quiet : Hour(claude: claude[hour] * million * strength[index] / 4, codex: index % 3 == 0 ? codex[hour] * million : 0)
                }, grok: (0..<24).map { hour in (9...18).contains(hour) ? Double((hour + index) % 4 + 1) : 0 })
            },
            typicalDay: typical.map { Double($0 * million) },
            fullPetal: 110 * million,
            heatCuts: [12, 30, 55, 85, 125].map { $0 * million },
            limits: [
                MeterSample(vendor: .anthropic, window: "weekly", windowMinutes: 10_080, usedPercent: 41,
                            resetsAt: clock.time(on: "2026-10-18", hour: 18), time: clock.time(on: "2026-10-14", hour: 20, minute: 40)),
                MeterSample(vendor: .openAI, window: "weekly", windowMinutes: 10_080, usedPercent: 12,
                            resetsAt: clock.time(on: "2026-10-19", hour: 7), time: clock.time(on: "2026-10-14", hour: 16, minute: 2)),
                MeterSample(vendor: .xAI, window: "weekly", windowMinutes: 10_080, usedPercent: 63,
                            resetsAt: clock.time(on: "2026-10-19", hour: 8), time: clock.time(on: "2026-10-14", hour: 20, minute: 45)),
            ],
            machines: [Machine(name: "mini", lastReport: clock.time(on: "2026-10-14", hour: 20, minute: 55))]
        )
    }()
}
