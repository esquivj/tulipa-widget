import Foundation
import SwiftUI
import Testing
import TokenLedger
@testable import RhythmKit

struct PlateTests {
    @Test func `the plate's typical day is one closed pencil line through every hour's typical length`() {
        let dial = BloomGeometry(side: 372, fullPetal: 100)
        let typical = (0..<24).map { Double($0 % 5) * 20 }
        var ends: [CGPoint] = []
        TypicalOutline(dial: dial, typical: typical).path(in: CGRect(x: 0, y: 0, width: 372, height: 372)).forEach { element in
            if case .curve(to: let point, control1: _, control2: _) = element { ends.append(point) }
        }
        #expect(ends.count == 24)
        for (hour, value) in typical.enumerated() {
            let point = dial.point(hour: Double(hour) + 0.5, radius: dial.length(value))
            #expect(ends.contains { hypot($0.x - point.x, $0.y - point.y) < 0.001 })
        }
        #expect(TypicalOutline(dial: dial, typical: []).path(in: .zero).isEmpty)
    }

    @Test func `the plate names the numbers' day in words, in their own time zone`() {
        var snapshot = WidgetSnapshot.sample
        #expect(snapshot.plateDay == "Wednesday, 14 October")
        snapshot.date = "2026-10-31"
        #expect(snapshot.plateDay == "Saturday, 31 October")
        // Late on Oct 31 in Los Angeles is already Nov 1 in UTC; the waiting plate writes the phone's own day.
        let late = snapshot.clock.time(on: "2026-10-31", hour: 21, minute: 30)
        #expect(plateDay(late, in: snapshot.clock.timeZone) == "Saturday, 31 October")
        #expect(plateDay(late, in: TimeZone(identifier: "UTC")!) == "Sunday, 1 November")
    }

    @Test func `each tool's line says what's left of its week and the whole weekday it resets`() {
        let snapshot = WidgetSnapshot.sample
        #expect(snapshot.plateLines(at: snapshot.asOf) == [
            PlateLine(tool: .claude, value: "59% left", resets: "resets Sunday"),
            PlateLine(tool: .codex, value: "88% left", resets: "resets Monday"),
            PlateLine(tool: .grok, value: "37% left", resets: "resets Monday"),
        ])
        // The widget keeps its short weekdays.
        #expect(UsageRow.rows(snapshot: snapshot, at: snapshot.asOf).first?.state == .left(fraction: 0.59, percent: "59%", resets: "Sun"))
    }

    @Test func `the plate says when its numbers were last updated, when they're the saved ones, and which Mac is silent`() {
        var snapshot = WidgetSnapshot.sample
        #expect(snapshot.plateNotes(at: snapshot.asOf, saved: false) == ["Last updated at 9:00 PM."])
        snapshot.machines.append(WidgetSnapshot.Machine(name: "macbook", lastReport: snapshot.clock.time(on: "2026-10-13", hour: 21, minute: 15)))
        let next = snapshot.clock.time(on: "2026-10-15", hour: 8)
        #expect(snapshot.plateNotes(at: next, saved: true) == [
            "Last updated yesterday at 9:00 PM.",
            "Your phone can’t reach the Mac mini, so these are the saved numbers.",
            "The MacBook last reported Tuesday at 9:15 PM.",
        ])
    }
}
