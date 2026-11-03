import Foundation
import Testing
import TokenLedger
@testable import RhythmKit

/// The widget statechart's four bugs, replayed through the timeline the widget loads. Each
/// test takes the chart's numbered steps, then checks what the widget shows at the end: where the dot sits and what
/// it says.
struct RhythmTimelineTests {
    let clock = LocalClock(TimeZone(identifier: "America/Los_Angeles")!)
    let folder = FileManager.default.temporaryDirectory.appending(path: "timeline-tests-\(UUID().uuidString)")
    /// Nothing listens on port 9, so the request fails at once, as it does off the tailnet.
    let unreachable = URL(string: "http://127.0.0.1:9/tokenwidget/snapshot.json")!

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    /// The mini's snapshot of `day` as published at `asOf`: Claude busy every hour from 9 AM through asOf's hour.
    func published(_ day: String, asOf: Date) -> WidgetSnapshot {
        let last = clock.dayAndHour(asOf).hour
        let hours = (0..<24).map { (9...last).contains($0) ? WidgetSnapshot.Hour(claude: 2_000_000, codex: 0) : .quiet }
        return WidgetSnapshot(date: day, timeZone: "America/Los_Angeles", asOf: asOf, days: [WidgetSnapshot.Day(date: day, hours: hours)],
                              typicalDay: Array(repeating: 0, count: 24), fullPetal: 2_000_000, heatCuts: [1, 2, 3, 4, 5], machines: [])
    }

    /// The mini serving `snapshot`, as a file URL, which the feed reads like a 200.
    func mini(serving snapshot: WidgetSnapshot) throws -> URL {
        let file = folder.appending(path: "served-\(UUID().uuidString).json")
        try LedgerJSON.encoder().encode(snapshot).write(to: file)
        return file
    }

    /// What iOS shows at `time`: the last moment whose date has come.
    func seen(_ timeline: RhythmTimeline, at time: Date) -> RhythmTimeline.Moment {
        timeline.moments.last { $0.date <= time } ?? timeline.moments[0]
    }

    @Test func `with no snapshot it can read, the widget waits for the mini instead of drawing the invented week`() async {
        // Bug 1: a fresh install off the tailnet, and the widget refreshes without the mini, with nothing saved.
        let timeline = await RhythmTimeline.load(now: clock.time(on: "2026-10-30", hour: 14, minute: 40), from: unreachable,
                                                 cache: folder.appending(path: "none.json"))
        #expect(!timeline.moments.isEmpty)
        #expect(timeline.moments.allSatisfy { $0.snapshot == nil })
        #expect(RhythmWaiting.line == "Waiting for the Mac mini")
    }

    @Test func `numbers more than an hour old keep the dot at their time and say when they're from`() async throws {
        let cache = folder.appending(path: "cache.json")
        let feed = try mini(serving: published("2026-10-30", asOf: clock.time(on: "2026-10-30", hour: 14, minute: 10)))
        // Bug 2: the widget refreshes from the mini at 2:12 PM, and a second hour passes without a refresh.
        let fetched = await RhythmTimeline.load(now: clock.time(on: "2026-10-30", hour: 14, minute: 12), from: feed, cache: cache)
        // Bug 3: you leave the tailnet, the refresh at 3:12 PM redraws the saved copy, and another hour passes.
        let saved = await RhythmTimeline.load(now: clock.time(on: "2026-10-30", hour: 15, minute: 12), from: unreachable, cache: cache)
        for timeline in [fetched, saved] {
            let moment = seen(timeline, at: clock.time(on: "2026-10-30", hour: 16, minute: 5))
            let snapshot = try #require(moment.snapshot)
            #expect(snapshot.shown(at: moment.date).nowHour == 14)
            #expect(snapshot.status(installExpires: nil, now: moment.date)?.line == "As of 2:10 PM")
        }
        // Within the hour the dot still moves on, and nothing extra is said.
        let moment = seen(fetched, at: clock.time(on: "2026-10-30", hour: 15, minute: 5))
        let snapshot = try #require(moment.snapshot)
        #expect(snapshot.shown(at: moment.date).nowHour == 15)
        #expect(snapshot.status(installExpires: nil, now: moment.date) == nil)
    }

    @Test func `after midnight, yesterday's numbers stay off today's clock and say whose they are`() async throws {
        let cache = folder.appending(path: "cache.json")
        let yesterday = published("2026-10-30", asOf: clock.time(on: "2026-10-30", hour: 23, minute: 50))
        let feed = try mini(serving: yesterday)
        // Bug 4, steps 1 and 2: the widget refreshes from the mini at 11:52 PM, and midnight passes.
        let first = await RhythmTimeline.load(now: clock.time(on: "2026-10-30", hour: 23, minute: 52), from: feed, cache: cache)
        #expect(first.moments.map(\.date) == [clock.time(on: "2026-10-30", hour: 23), clock.time(on: "2026-10-31", hour: 0)])
        // Steps 3 and 4: you leave the tailnet, and the refresh 30 minutes later redraws the saved copy.
        let later = await RhythmTimeline.load(now: clock.time(on: "2026-10-31", hour: 0, minute: 22), from: unreachable, cache: cache)
        for moment in [seen(first, at: clock.time(on: "2026-10-31", hour: 0, minute: 5)), seen(later, at: clock.time(on: "2026-10-31", hour: 0, minute: 23))] {
            let snapshot = try #require(moment.snapshot)
            let status = snapshot.status(installExpires: nil, now: moment.date)
            #expect(snapshot.shown(at: moment.date).nowHour == 23)
            #expect(status?.line == "Yesterday's numbers")
            #expect(snapshot.spoken(status: status).hasPrefix("\(spokenCount(yesterday.today.total)) tokens yesterday"))
        }
    }
}
