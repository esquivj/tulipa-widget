import AppIntents
import RhythmKit
import SwiftUI
import TokenLedger
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    /// Nil while the phone has no snapshot it can read.
    let snapshot: WidgetSnapshot?
    var installExpires: Date?
    /// The moment the views judge the numbers at. The placeholder and the gallery leave it out, so the invented week
    /// draws as current there.
    var now: Date?
}

/// Tulipa has nothing to configure; the intent exists so the timeline can be async.
struct RhythmIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Tulipa"
}

/// Each refresh fetches the mini's snapshot over the tailnet, or keeps the cached one, or has none. Between refreshes the
/// timeline moves on once an hour until the snapshot's day ends and once more at its midnight, and it asks for the next
/// refresh in 30 minutes (`RhythmTimeline`). Each moment's view places the dot and says how current the numbers are.
struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, snapshot: .sample)
    }

    /// The gallery previews the invented week; anywhere else the widget draws only numbers it has.
    func snapshot(for configuration: RhythmIntent, in context: Context) async -> Entry {
        context.isPreview ? Entry(date: .now, snapshot: .sample) : Entry(date: .now, snapshot: SnapshotFeed.cached(), now: .now)
    }

    func timeline(for configuration: RhythmIntent, in context: Context) async -> Timeline<Entry> {
        let timeline = await RhythmTimeline.load()
        let expires = InstallExpiry.read()
        let entries = timeline.moments.map { Entry(date: $0.date, snapshot: $0.snapshot, installExpires: expires, now: $0.date) }
        return Timeline(entries: entries, policy: .after(timeline.reload))
    }
}

/// Tinted and clear Home Screens both arrive as accented; the system tints the parts marked accentable.
private func rhythmLook(_ mode: WidgetRenderingMode, _ scheme: ColorScheme) -> RhythmLook {
    if mode == .accented { return .accented(tint: nil) }
    if mode == .vibrant { return .vibrant }
    return scheme == .dark ? .dark : .light
}

struct RhythmEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetContentMargins) private var margins
    let entry: Entry

    private var look: RhythmLook { rhythmLook(mode, scheme) }

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .systemMedium: RhythmMedium(snapshot: snapshot, look: look, installExpires: entry.installExpires, now: entry.now)
                case .systemLarge: RhythmLarge(snapshot: snapshot, look: look, installExpires: entry.installExpires, now: entry.now)
                case .accessoryRectangular: RhythmRectangular(snapshot: snapshot, look: look, installExpires: entry.installExpires, now: entry.now)
                default: RhythmSmall(snapshot: snapshot, look: look, installExpires: entry.installExpires, now: entry.now)
                }
            } else {
                switch family {
                case .systemMedium, .systemLarge: RhythmWaiting(size: .wide, look: look)
                case .accessoryRectangular: RhythmWaiting(size: .rectangular, look: look)
                default: RhythmWaiting(size: .small, look: look)
                }
            }
        }
        .environment(\.rhythmMargins, margins)
    }
}

/// The views pad by the system's margins, which the entry views hand them (`rhythmMargins`). The system's own padding is
/// off so the small widget's bloom can take Apple's tighter margins for graphics.
struct RhythmWidget: Widget {
    var body: some WidgetConfiguration {
        // The kind keeps the widget's first name: a new one would drop every widget already placed.
        AppIntentConfiguration(kind: "Rhythm", intent: RhythmIntent.self, provider: Provider()) { entry in
            RhythmEntryView(entry: entry).containerBackground(for: .widget) { RhythmBackground() }
        }
        .configurationDisplayName("Tulipa")
        .description("Your Claude, Codex and Grok use, hour by hour.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
        .contentMarginsDisabled()
    }
}

/// The second Lock Screen widget: what's left of each tool's week, from the same timeline.
struct UsageLeftEntryView: View {
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetContentMargins) private var margins
    let entry: Entry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                RhythmUsageLeft(snapshot: snapshot, look: rhythmLook(mode, scheme), now: entry.now)
            } else {
                RhythmWaiting(size: .rectangular, look: rhythmLook(mode, scheme))
            }
        }
        .environment(\.rhythmMargins, margins)
    }
}

struct UsageLeftWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "RhythmUsageLeft", intent: RhythmIntent.self, provider: Provider()) { entry in
            UsageLeftEntryView(entry: entry).containerBackground(for: .widget) { RhythmBackground() }
        }
        .configurationDisplayName("Usage Left")
        .description("How much of each tool's weekly limit is left, and when it resets.")
        .supportedFamilies([.accessoryRectangular])
        .contentMarginsDisabled()
    }
}

/// The Week widget: the last seven days hour by hour, from the same timeline, on the Home Screen and as the
/// Lock Screen's rectangle and circle.
struct WeekEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetContentMargins) private var margins
    let entry: Entry

    private var look: RhythmLook { rhythmLook(mode, scheme) }

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                switch family {
                case .systemMedium: RhythmWeekMedium(snapshot: snapshot, look: look, installExpires: entry.installExpires, now: entry.now)
                case .systemLarge: RhythmWeekLarge(snapshot: snapshot, look: look, installExpires: entry.installExpires, now: entry.now)
                case .accessoryRectangular: RhythmWeekRectangular(snapshot: snapshot, look: look, installExpires: entry.installExpires, now: entry.now)
                case .accessoryCircular: RhythmWeekCircular(snapshot: snapshot, look: look, installExpires: entry.installExpires, now: entry.now)
                default: RhythmWeekSmall(snapshot: snapshot, look: look, installExpires: entry.installExpires, now: entry.now)
                }
            } else {
                switch family {
                case .systemMedium, .systemLarge: RhythmWaiting(size: .wide, look: look)
                case .accessoryRectangular: RhythmWaiting(size: .rectangular, look: look)
                case .accessoryCircular: RhythmWaiting(size: .circular, look: look)
                default: RhythmWaiting(size: .small, look: look)
                }
            }
        }
        .environment(\.rhythmMargins, margins)
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "RhythmWeek", intent: RhythmIntent.self, provider: Provider()) { entry in
            WeekEntryView(entry: entry).containerBackground(for: .widget) { RhythmBackground() }
        }
        .configurationDisplayName("Week")
        .description("Your last seven days, hour by hour.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular])
        .contentMarginsDisabled()
    }
}

@main
struct RhythmWidgets: WidgetBundle {
    var body: some Widget {
        RhythmWidget()
        UsageLeftWidget()
        WeekWidget()
    }
}
