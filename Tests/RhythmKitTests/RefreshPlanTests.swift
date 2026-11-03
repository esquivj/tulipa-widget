import Foundation
import RhythmKit
import Testing
import TokenLedger

struct RefreshPlanTests {
    let clock = LocalClock(TimeZone(identifier: "America/Los_Angeles")!)

    @Test func `at every hour the widget asks again in 30 minutes and still moves on to the day's end, and its midnight`() {
        for hour in 0..<24 {
            let now = clock.time(on: "2026-10-14", hour: hour, minute: 47)
            let plan = RefreshPlan(snapshot: .sample, now: now)
            #expect(plan.reload == now.addingTimeInterval(30 * 60))
            #expect(plan.entries.first == clock.time(on: "2026-10-14", hour: hour))
            #expect(plan.entries.dropLast().last == clock.time(on: "2026-10-14", hour: 23))
            #expect(plan.entries.last == clock.time(on: "2026-10-15", hour: 0))
            #expect(plan.entries.count == 25 - hour)
        }
    }

    @Test func `a snapshot from an earlier day still draws now and asks again in 30 minutes`() {
        let now = clock.time(on: "2026-10-15", hour: 8, minute: 5)
        let plan = RefreshPlan(snapshot: .sample, now: now)
        #expect(plan.entries == [clock.time(on: "2026-10-15", hour: 8)])
        #expect(plan.reload == now.addingTimeInterval(30 * 60))
    }

    @Test func `with no snapshot the widget draws this hour and asks again in 30 minutes`() {
        let now = clock.time(on: "2026-10-15", hour: 8, minute: 5)
        let plan = RefreshPlan(snapshot: nil, now: now)
        #expect(plan.entries == [Calendar.current.dateInterval(of: .hour, for: now)!.start])
        #expect(plan.reload == now.addingTimeInterval(30 * 60))
    }
}
