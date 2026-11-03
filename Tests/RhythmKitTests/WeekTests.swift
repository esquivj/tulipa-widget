import Foundation
import SwiftUI
import Testing
import TokenLedger
@testable import RhythmKit

/// The Week widget: the heatmap with hard edges, the days before in the ink and today in its tools' colors.
struct WeekTests {
    /// The sample week, its numbers' day published at 2:10 PM, with nothing after.
    static let early: WidgetSnapshot = {
        var snapshot = WidgetSnapshot.sample
        snapshot.asOf = snapshot.clock.time(on: snapshot.date, hour: 14, minute: 10)
        return snapshot
    }()

    /// Juan's third rule, as the bloom keeps it: the hours after the last numbers never look quiet. Today's row and
    /// ring end at the hour shown, where the bloom's dot is, while the numbers are current, and at their own hour once
    /// they're old.
    @Test func `today's row stops at the hour shown, and the days before draw all 24`() {
        let snapshot = Self.early, clock = snapshot.clock
        let today = snapshot.today
        for (now, hours) in [(nil, 0..<15), (clock.time(on: snapshot.date, hour: 14, minute: 40), 0..<15),
                             (clock.time(on: snapshot.date, hour: 15, minute: 5), 0..<16), (clock.time(on: snapshot.date, hour: 17), 0..<15)] {
            let shown = snapshot.shown(at: now)
            #expect(shown.hoursDrawn(today) == hours, "at \(String(describing: now))")
            #expect(shown.hoursDrawn(today).last == shown.nowHour)
        }
        for day in snapshot.daysBefore { #expect(snapshot.hoursDrawn(day) == 0..<24) }
        #expect(snapshot.hoursDrawn(WidgetSnapshot.Day(date: "2026-10-15", hours: Array(repeating: .quiet, count: 24))).isEmpty)
    }

    @Test func `the rings draw every hour of the days before, and today's up to the hour shown`() {
        let snapshot = Self.early
        let dial = GrowthRings<EmptyView>.dial(in: 72, fullPetal: snapshot.fullPetal)
        var cells = 0
        var farthest: CGFloat = 0, nearest = CGFloat.infinity
        for layer in GrowthRings<EmptyView>.layers(snapshot: snapshot, dial: dial) {
            layer.path.forEach { element in
                switch element {
                case .closeSubpath: cells += 1
                case .move(to: let p), .line(to: let p):
                    let radius = hypot(p.x - dial.center.x, p.y - dial.center.y)
                    farthest = max(farthest, radius)
                    nearest = min(nearest, radius)
                default: break
                }
            }
        }
        #expect(cells == 6 * 24 + 15)
        // From where the petals start to half a point inside the 72-point circle.
        #expect(abs(farthest - 35.5) < 0.001 && abs(dial.outer - 35.5) < 0.001)
        #expect(abs(nearest - dial.petalStart) < 0.01)
    }

    @Test func `each cell is empty, a day before at its level, or today's in whoever wrote more`() {
        let snapshot = WidgetSnapshot.sample
        let before = snapshot.daysBefore[0], today = snapshot.today
        let busy = (0..<24).first { before.hours[$0].total > 0 }!
        #expect(HourCell(day: before, hour: busy, in: snapshot) == .past(level: snapshot.level(before.hours[busy].total)))
        #expect(HourCell(day: today, hour: 15, in: snapshot) == .today(.codex, level: snapshot.level(today.hours[15].total)))
        #expect(HourCell(day: today, hour: 10, in: snapshot) == .today(.claude, level: snapshot.level(today.hours[10].total)))
        #expect(HourCell(day: today, hour: 3, in: snapshot) == .empty)
        #expect(HourCell(day: today, hour: 10, in: snapshot).accented && !HourCell(day: before, hour: busy, in: snapshot).accented)
    }

    /// The days before are the ink at half their heat level's strength: an opacity of the ink in color and tinted, and
    /// an opaque gray on the Lock Screen.
    @Test(arguments: [RhythmLook.light, .dark, .accented(tint: nil), .vibrant])
    func `the days before are the ink at half their heat strength`(look: RhythmLook) {
        let palette = look.palette
        let ink = palette.primary.resolve(in: EnvironmentValues())
        for level in 1...6 {
            let cell = palette.past(level: level).resolve(in: EnvironmentValues())
            let strength = RhythmPalette.levelOpacity[level] / 2
            if case .vibrant = look {
                #expect(abs(Double(cell.opacity) - 1) < 0.001 && abs(Double(cell.red) - strength) < 0.01)
            } else {
                #expect(abs(Double(cell.opacity) - strength) < 0.001, "level \(level) in \(look)")
                #expect(cell.red == ink.red && cell.green == ink.green && cell.blue == ink.blue)
            }
        }
        #expect(palette.past(level: 0) == palette.empty)
    }

    @Test func `the week's range names its days, across two months too`() {
        var snapshot = WidgetSnapshot.sample
        #expect(snapshot.weekRange() == "8 – 14 October")
        #expect(snapshot.weekRange(abbreviated: true) == "8 – 14 Oct")
        #expect(snapshot.weekRange(to: " to ") == "8 to 14 October")
        snapshot.days = snapshot.clock.days(endingAt: "2026-11-04", count: 7).map { WidgetSnapshot.Day(date: $0, hours: Array(repeating: .quiet, count: 24)) }
        snapshot.date = "2026-11-04"
        #expect(snapshot.weekRange() == "29 October – 4 November")
        #expect(snapshot.weekRange(abbreviated: true) == "29 Oct – 4 Nov")
        #expect(snapshot.weekday("2026-11-04") == "Wed" && snapshot.weekday("2026-11-04", initial: true) == "W")
    }

    /// Juan's second rule on the Lock Screen's circle, which has room for one word: another day's numbers name their
    /// weekday in the total's place, even when a reinstall is due and takes the status.
    @Test func `the circle names another day's numbers by their weekday, even when a reinstall is due`() {
        let snapshot = WidgetSnapshot.sample, clock = snapshot.clock
        let total = TokenCount.short(snapshot.today.total)
        #expect(snapshot.circleMiddle(at: nil) == total)
        #expect(snapshot.circleMiddle(at: clock.time(on: snapshot.date, hour: 23)) == total)
        let morning = clock.time(on: "2026-10-15", hour: 9)
        #expect(snapshot.circleMiddle(at: morning) == "Wed")
        #expect(snapshot.status(installExpires: morning.addingTimeInterval(3600), now: morning) == .reinstall(by: "Oct 15"))
    }

    @Test func `VoiceOver hears the week, then the numbers' day`() {
        let snapshot = WidgetSnapshot.sample
        let spoken = snapshot.spokenWeek(status: nil)
        #expect(spoken.hasPrefix("\(spokenCount(snapshot.weekTotal)) tokens from 8 to 14 October. "))
        #expect(spoken.hasSuffix(snapshot.spoken(status: nil)))
        #expect(snapshot.weekTotal == snapshot.days.reduce(0) { $0 + $1.total })
    }
}
