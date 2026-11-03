import Foundation
import TokenLedger

/// The widget's timeline: the snapshot to draw at each of `RefreshPlan`'s moments, or none while the phone has no
/// snapshot it can read. Each moment's view places the dot and says how current the numbers are from its date.
public struct RhythmTimeline: Sendable {
    public struct Moment: Sendable, Equatable {
        public let date: Date
        /// Nil while the phone has no snapshot it can read: the widget then says it's waiting for the mini.
        public let snapshot: WidgetSnapshot?
    }

    public let moments: [Moment]
    public let reload: Date

    public init(snapshot: WidgetSnapshot?, now: Date) {
        let plan = RefreshPlan(snapshot: snapshot, now: now)
        moments = plan.entries.map { Moment(date: $0, snapshot: snapshot) }
        reload = plan.reload
    }

    /// The feed's snapshot, else the cache, else none. Never the invented week, which only previews draw.
    public static func load(now: Date = .now, from url: URL? = SnapshotFeed.url, cache: URL = SnapshotFeed.cacheFile) async -> RhythmTimeline {
        RhythmTimeline(snapshot: await SnapshotFeed.latest(from: url, cache: cache), now: now)
    }
}
