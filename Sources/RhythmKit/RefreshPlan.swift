import Foundation
import TokenLedger

/// When the widget draws and when it asks for fresh numbers. The timeline moves the clock's hand at each hour until the
/// snapshot's day ends, and once more at that midnight, when the numbers become another day's. It asks iOS for a new
/// snapshot 30 minutes after each refresh: about 48 a day, inside a widget's budget of 40 to 70. Asking only after the
/// last hour's entry held the day's first numbers until midnight.
public struct RefreshPlan: Sendable {
    public static let interval: TimeInterval = 30 * 60

    /// One moment per hour, from the start of the current one to the end of the snapshot's day, then the midnight that
    /// ends it. Just the current hour when there's no snapshot, or its day has already ended.
    public let entries: [Date]
    /// When to ask for a new snapshot.
    public let reload: Date

    public init(snapshot: WidgetSnapshot?, now: Date) {
        let zone = snapshot.flatMap { TimeZone(identifier: $0.timeZone) } ?? .current
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let clock = LocalClock(zone)
        let start = calendar.dateInterval(of: .hour, for: now)?.start ?? now
        let sameDay = (0..<24).map { start.addingTimeInterval(Double($0) * 3600) }.filter { clock.dayAndHour($0).date == snapshot?.date }
        if let last = sameDay.last, let midnight = calendar.dateInterval(of: .day, for: last)?.end {
            entries = sameDay + [midnight]
        } else {
            entries = [start]
        }
        reload = now.addingTimeInterval(Self.interval)
    }
}
