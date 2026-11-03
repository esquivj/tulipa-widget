import SwiftUI
import TokenLedger

/// The day the numbers are from, like the caption under a botanical plate: "31 October", in Geist Serif.
/// The small widget puts it in its bottom-left corner, and the large one under its key.
struct PlateCaption: View {
    let snapshot: WidgetSnapshot
    let palette: RhythmPalette

    var body: some View {
        Text(snapshot.plateDate).rhythmFont(.caption).foregroundStyle(palette.caption).lineLimit(1)
    }
}

extension WidgetSnapshot {
    /// The numbers' day as a plate caption: "31 October". Another day's numbers name their own day.
    var plateDate: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeZone = clock.timeZone
        formatter.dateFormat = "d MMMM"
        return formatter.string(from: clock.time(on: date, hour: 12))
    }

    /// The small widget's caption sits in the corner where midnight to 6 AM draw, the bottom left with noon at the top,
    /// so it shows only on a day with nothing in those hours. Its petals never move for it.
    var captionFits: Bool {
        !(0..<6).contains { hour in today.hours[hour].total > 0 || (hour < today.grok.count && today.grok[hour] > 0) }
    }
}
