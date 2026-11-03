import SwiftUI
import TokenLedger

/// Each tool's line in the medium and large widgets, the plate's lines in miniature: its mark and name, what's
/// left of its week as a bar and a percentage, and the day it resets, or when it's back, from the same readings as
/// Usage Left (`UsageRow`). The columns line up across the lines. Where the lines don't fit, as at a large text size on
/// a smaller iPhone, they drop the bar, then the time a tool is back, keeping the bar if that alone makes room.
struct ToolLines: View {
    let rows: [UsageRow]
    let palette: RhythmPalette
    /// The bar's width, or nil for the room the line leaves.
    var bar: CGFloat?
    @Environment(\.dynamicTypeSize) private var dynamicType

    /// The narrowest a bar may draw before the lines drop it.
    static let shortestBar: CGFloat = 24

    var body: some View {
        ViewThatFits(in: .horizontal) {
            lines(bar: true, time: true)
            lines(bar: false, time: true)
            lines(bar: true, time: false)
            lines(bar: false, time: false)
        }
    }

    private func lines(bar showsBar: Bool, time: Bool) -> some View {
        let mark = 10 * RhythmType.lockRow.scale(at: dynamicType)
        // Each column holds the widest of its texts in any line (`Widest`), so the columns line up.
        let names = rows.map(\.name)
        let percents = rows.compactMap { if case .left(_, let percent, _) = $0.state { percent } else { nil } }
        let resets = rows.compactMap { if case .left(_, _, let resets) = $0.state { resets } else { nil } }
        return VStack(alignment: .leading, spacing: 7) {
            ForEach(rows, id: \.name) { row in
                HStack(spacing: 6) {
                    HStack(spacing: 4) {
                        ToolMark(row.tool, palette: palette).frame(width: mark, height: mark)
                        Widest(row.name, of: names).rhythmFont(.lockRow).foregroundStyle(palette.primary)
                    }
                    switch row.state {
                    case .left(let fraction, let percent, let reset):
                        if showsBar {
                            WeekBar(fraction: fraction, palette: palette).frame(minWidth: bar ?? Self.shortestBar, maxWidth: bar ?? .infinity)
                        }
                        Widest(percent, of: percents, alignment: .trailing).rhythmFont(.lockRow).foregroundStyle(palette.primary)
                        Widest(reset, of: resets).rhythmFont(.unit).foregroundStyle(palette.tertiary)
                    case .out(let until, let day):
                        Text("back \((time ? until : day) ?? "when it resets")").rhythmFont(.unit).foregroundStyle(palette.primary)
                    case .unknown:
                        Text("no reading yet").rhythmFont(.unit).foregroundStyle(palette.tertiary)
                    }
                }
            }
        }
        .lineLimit(1)
    }
}
