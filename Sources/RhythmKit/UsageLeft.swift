import SwiftUI
import TokenLedger

/// The second Lock Screen widget: what's left of each tool's weekly window, as the Figma file's Rhythm Usage Left
/// (layout A, bars). iOS draws the Lock Screen in one color, so each tool's mark and name say which tool is which. A tool
/// at 0% says when it's back instead of drawing an empty bar, and the title says when the numbers are from once they're
/// old. Each column is as wide as its widest text and the bars take what's left, so the text keeps its size at any text
/// size up to the cap.
public struct RhythmUsageLeft: View {
    let snapshot: WidgetSnapshot
    let look: RhythmLook
    let now: Date?
    @Environment(\.rhythmMargins) private var margins
    @Environment(\.dynamicTypeSize) private var dynamicType

    public init(snapshot: WidgetSnapshot, look: RhythmLook, now: Date? = nil) {
        self.snapshot = snapshot
        self.look = look
        self.now = now
    }

    public var body: some View {
        let palette = look.palette
        let now = now ?? snapshot.asOf
        let rows = UsageRow.rows(snapshot: snapshot, at: now)
        let title = UsageRow.title(snapshot: snapshot, at: now)
        let mark = 10 * RhythmType.lockRow.scale(at: dynamicType)
        // Each column holds the widest of its texts in any row (`Widest`), so the columns line up.
        let names = rows.map(\.name)
        let percents = rows.compactMap { if case .left(_, let percent, _) = $0.state { percent } else { nil } }
        let resets = rows.compactMap { if case .left(_, _, let resets) = $0.state { resets } else { nil } }
        VStack(alignment: .leading, spacing: 4) {
            Text(title).rhythmFont(.unit).foregroundStyle(palette.secondary)
            ForEach(rows, id: \.name) { row in
                HStack(spacing: 6) {
                    HStack(spacing: 3) {
                        ToolMark(row.tool, palette: palette).frame(width: mark, height: mark)
                        Widest(row.name, of: names).rhythmFont(.lockRow).foregroundStyle(palette.primary)
                    }
                    switch row.state {
                    case .left(let fraction, let percent, let reset):
                        WeekBar(fraction: fraction, palette: palette)
                        Widest(percent, of: percents, alignment: .trailing).rhythmFont(.lockRow).foregroundStyle(palette.primary)
                        Widest(reset, of: resets).rhythmFont(.unit).foregroundStyle(palette.tertiary)
                    case .out(let until, let day):
                        // When it's back, or at a large text size only the day.
                        ViewThatFits(in: .horizontal) {
                            Text("back \(until ?? "when it resets")").minimumScaleFactor(1)
                            Text("back \(day ?? "when it resets")")
                        }
                        .rhythmFont(.unit)
                        .foregroundStyle(palette.primary)
                        Spacer(minLength: 0)
                    case .unknown:
                        Text("no reading yet").rhythmFont(.unit).foregroundStyle(palette.tertiary)
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .lineLimit(1)
        .padding(margins ?? .lockScreen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([title] + rows.map(\.spoken)).joined(separator: ". "))
    }
}

/// What's left of a tool's week as a 5-point bar, in Usage Left and the widgets' tool lines: the ink over an empty
/// track.
struct WeekBar: View {
    let fraction: Double
    let palette: RhythmPalette

    var body: some View {
        RoundedRectangle(cornerRadius: 2.5).fill(palette.typical)
            .overlay(alignment: .leading) {
                GeometryReader { bar in
                    RoundedRectangle(cornerRadius: 2.5).fill(palette.now).frame(width: bar.size.width * fraction)
                }
            }
            .frame(height: 5)
    }
}

/// `text` as wide as the widest of `all`, which its column holds in every row, at its full size.
struct Widest: View {
    let text: String
    let all: [String]
    let alignment: SwiftUI.Alignment

    init(_ text: String, of all: [String], alignment: SwiftUI.Alignment = .leading) {
        self.text = text
        self.all = all
        self.alignment = alignment
    }

    var body: some View {
        ZStack(alignment: alignment) {
            ForEach(all.indices, id: \.self) { Text(all[$0]).hidden() }
            Text(text)
        }
        .fixedSize()
    }
}

/// One tool's row: its mark and name, and what's left of its week at the moment shown.
struct UsageRow: Equatable {
    enum State: Equatable {
        /// `fraction` of the week left, "65%", and when it resets: "Tue", or the time if that's today.
        case left(fraction: Double, percent: String, resets: String)
        /// Nothing left: back at "Wed 8:02 AM", or just the time if that's today, or nil when the reading has no reset
        /// time. `day` drops the time, "Wed", for when it won't fit.
        case out(until: String?, day: String?)
        /// The hub has no reading of this tool yet.
        case unknown
    }

    let tool: PetalTool
    let state: State

    var name: String { tool.name }

    var spoken: String {
        switch state {
        case .left(_, let percent, let resets): "\(name) \(percent) left, resets \(resets)"
        case .out(let until, _): "\(name) out until \(until ?? "it resets")"
        case .unknown: "\(name) has no reading yet"
        }
    }

    /// Claude, Codex and Grok in that order, each from its newest weekly reading. The widget names the weekdays short
    /// ("Tue"); the app's plate spells them out.
    static func rows(snapshot: WidgetSnapshot, at now: Date, weekday: Date.FormatStyle.Symbol.Weekday = .abbreviated) -> [UsageRow] {
        [(Vendor.anthropic, PetalTool.claude), (.openAI, .codex), (.xAI, .grok)].map { vendor, tool in
            guard let reading = snapshot.limits.filter({ $0.vendor == vendor && $0.window == "weekly" }).max(by: { $0.time < $1.time }) else {
                return UsageRow(tool: tool, state: .unknown)
            }
            let left = reading.percentLeft(at: now)
            let label = { (withTime: Bool) in reading.resetsAt.map { snapshot.resetLabel($0, at: now, withTime: withTime, weekday: weekday) } }
            guard left >= 0.5 else {
                return UsageRow(tool: tool, state: .out(until: label(true), day: label(false)))
            }
            return UsageRow(tool: tool, state: .left(fraction: left / 100, percent: "\(Int(left.rounded()))%", resets: label(false) ?? ""))
        }
    }

    /// "Left this week", or when the numbers are from once they're more than an hour old.
    static func title(snapshot: WidgetSnapshot, at now: Date) -> String {
        switch snapshot.freshness(at: now) {
        case .current: "Left this week"
        case .old(let time): "Left as of \(time)"
        case .otherDay(let day): "Left as of \(day == "Yesterday" ? "yesterday" : day)"
        }
    }
}

extension WidgetSnapshot {
    /// When a window resets, from `now`: its time if that's today ("5:59 PM"), else its weekday ("Tue"), with the time
    /// too when `withTime` ("Wed 8:02 AM"). Times on the hour drop their ":00".
    func resetLabel(_ resets: Date, at now: Date, withTime: Bool, weekday: Date.FormatStyle.Symbol.Weekday = .abbreviated) -> String {
        let time = timeLabel(resets).replacingOccurrences(of: ":00 ", with: " ")
        if clock.dayAndHour(resets).date == clock.dayAndHour(now).date { return time }
        var style = Date.FormatStyle.dateTime.weekday(weekday).locale(Locale(identifier: "en_US"))
        style.timeZone = clock.timeZone
        let day = resets.formatted(style)
        return withTime ? "\(day) \(time)" : day
    }
}
