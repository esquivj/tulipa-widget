import Foundation
import Testing
import TokenLedger
@testable import RhythmKit

struct RhythmViewsTests {
    @Test func `the status speaks for the reinstall date first, then a silent Mac`() {
        var snapshot = WidgetSnapshot.sample
        snapshot.machines = [WidgetSnapshot.Machine(name: "macbook", lastReport: nil), WidgetSnapshot.Machine(name: "mini", lastReport: snapshot.asOf)]
        let tomorrow = snapshot.asOf.addingTimeInterval(24 * 3600)

        #expect(snapshot.status(installExpires: nil) == .silent(["macbook"]))
        #expect(snapshot.status(installExpires: tomorrow) == .reinstall(by: "Oct 15"))
        #expect(RhythmStatus.silent(["macbook"]).line == "MacBook hasn't reported")
        #expect(RhythmStatus.silent(["macbook", "studio"]).line == "2 Macs haven't reported")
    }

    @Test func `the status names another day's numbers, then old ones, after a reinstall and before a silent Mac`() {
        let snapshot = WidgetSnapshot.sample
        let clock = snapshot.clock
        #expect(snapshot.status(installExpires: nil, now: clock.time(on: "2026-10-14", hour: 21, minute: 30)) == nil)
        #expect(snapshot.status(installExpires: nil, now: clock.time(on: "2026-10-14", hour: 22, minute: 30)) == .old(since: "9:00 PM"))
        #expect(snapshot.status(installExpires: nil, now: clock.time(on: "2026-10-15", hour: 9)) == .otherDay("Yesterday"))
        #expect(snapshot.status(installExpires: nil, now: clock.time(on: "2026-10-17", hour: 9)) == .otherDay("Oct 14"))
        #expect(snapshot.status(installExpires: clock.time(on: "2026-10-16", hour: 9), now: clock.time(on: "2026-10-15", hour: 9)) == .reinstall(by: "Oct 16"))
        #expect(RhythmStatus.otherDay("Oct 14").line == "Oct 14's numbers")
        #expect(RhythmStatus.old(since: "9:00 PM").line == "As of 9:00 PM")
        #expect(snapshot.timeLabel(clock.time(on: "2026-10-14", hour: 0, minute: 5)) == "12:05 AM")
        #expect(snapshot.timeLabel(clock.time(on: "2026-10-14", hour: 12, minute: 40)) == "12:40 PM")
    }

    @Test func `the small widget's middle names the day or gives the numbers' time`() {
        let snapshot = WidgetSnapshot.sample
        let palette = RhythmLook.light.palette
        let yesterday = CenterLines(snapshot: snapshot, status: .otherDay("Yesterday"), palette: palette)
        #expect([yesterday.middle, yesterday.bottom] == ["yesterday", ""])
        let older = CenterLines(snapshot: snapshot, status: .otherDay("Oct 14"), palette: palette)
        #expect(older.middle == "Oct 14")
        let old = CenterLines(snapshot: snapshot, status: .old(since: "2:10 PM"), palette: palette)
        #expect([old.middle, old.bottom] == ["as of", "2:10 PM"])
    }

    @Test func `the middle reads just the day's total and "tokens", with or without a silent Mac`() {
        let snapshot = WidgetSnapshot.sample
        for status in [nil, RhythmStatus.silent(["macbook"])] {
            let lines = CenterLines(snapshot: snapshot, status: status, palette: RhythmLook.light.palette)
            #expect([lines.top, lines.middle, lines.bottom] == [TokenCount.short(snapshot.today.total), "tokens", ""])
        }
    }

    @Test func `the large widget's line ends with the seven days' total`() {
        var snapshot = WidgetSnapshot.sample
        snapshot.days = snapshot.days.map { day in
            WidgetSnapshot.Day(date: day.date, hours: [WidgetSnapshot.Hour(claude: 1_500_000_000, codex: 500_000_000)] + Array(repeating: .quiet, count: 23))
        }
        #expect(snapshot.weekLine == "14B this week")
        #expect(snapshot.todayLine == "75% Claude · busiest 12 AM")
    }

    @Test func `VoiceOver hears counts in words`() {
        #expect(spokenCount(1_146_000_000) == "1.1 billion")
        #expect(spokenCount(303_400_000) == "303 million")
        #expect(spokenCount(950) == "950")
    }
}
