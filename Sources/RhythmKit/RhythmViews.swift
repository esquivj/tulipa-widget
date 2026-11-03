import SwiftUI
import TokenLedger
import WidgetKit

// The widget's sizes, as in the Figma file. Each takes the snapshot and the look, so the widget, the app and the
// contact sheet draw the same thing. They pad by the margins in `rhythmMargins`, the system's in the widget. `now` is the
// moment shown, a timeline entry's date: it places the dot and says how current the numbers are (`Freshness`). Without
// it the numbers draw as current, as previews do.

/// Today's bloom over the six days before, with the day's total in the middle. A reinstall reminder takes the middle's
/// lower lines when it's due; the small widget has nowhere else to say it.
public struct RhythmSmall: View {
    let snapshot: WidgetSnapshot
    let look: RhythmLook
    let installExpires: Date?
    let now: Date?
    @Environment(\.rhythmMargins) private var margins
    @Environment(\.dynamicTypeSize) private var dynamicType

    public init(snapshot: WidgetSnapshot, look: RhythmLook, installExpires: Date? = nil, now: Date? = nil) {
        self.snapshot = snapshot
        self.look = look
        self.installExpires = installExpires
        self.now = now
    }

    public var body: some View {
        let palette = look.palette
        let shown = snapshot.shown(at: now)
        let status = snapshot.status(installExpires: installExpires, now: now)
        let margins = margins ?? .homeScreen
        // The bloom is the whole widget, a graphic, so it takes Apple's tighter margins. The caption sits in the corner
        // where midnight to 6 AM draw, at the standard leading margin, and ends just above 12a, which it would otherwise
        // run into.
        Bloom(snapshot: shown, palette: palette) { dial in
            CenterLabel(lines: CenterLines(snapshot: shown, status: status, palette: palette), large: false, dial: dial, palette: palette)
        }
        .padding(margins.graphic)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottomLeading) {
            if shown.captionFits {
                PlateCaption(snapshot: shown, palette: palette)
                    .padding(.bottom, max(margins.bottom, margins.graphic.bottom + HourNames.room(at: dynamicType) + 2))
                    .padding(.leading, margins.leading)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spoken(status: status))
    }
}

/// The app's plate in miniature (the Double bloom): today's bloom at left, and at right the numbers' day, who
/// did the work and when, and what's left of each tool's week. A reinstall reminder, another day's or old numbers, or a
/// silent Mac takes the share line's place.
public struct RhythmMedium: View {
    let snapshot: WidgetSnapshot
    let look: RhythmLook
    let installExpires: Date?
    let now: Date?
    @Environment(\.rhythmMargins) private var margins

    public init(snapshot: WidgetSnapshot, look: RhythmLook, installExpires: Date? = nil, now: Date? = nil) {
        self.snapshot = snapshot
        self.look = look
        self.installExpires = installExpires
        self.now = now
    }

    public var body: some View {
        let palette = look.palette
        let shown = snapshot.shown(at: now)
        let status = snapshot.status(installExpires: installExpires, now: now)
        let rows = UsageRow.rows(snapshot: snapshot, at: now ?? snapshot.asOf)
        let margins = margins ?? .homeScreen
        GeometryReader { proxy in
            let content = proxy.size.inset(by: margins)
            let side = max(0, min(content.height, (content.width - 18) / 2))
            HStack(spacing: 18) {
                Bloom(snapshot: shown, palette: palette) { dial in
                    CenterLabel(lines: CenterLines(snapshot: shown, status: nil, palette: palette), large: false, dial: dial, palette: palette)
                }
                .frame(width: side, height: side)
                // The day and its line sit level with the dial's top, and the tools' lines below its middle.
                VStack(alignment: .leading, spacing: 0) {
                    Text(shown.plateDay).rhythmFont(.day).foregroundStyle(palette.primary).lineLimit(1)
                    ShareLine(snapshot: shown, status: status, palette: palette).padding(.top, 2)
                    Spacer(minLength: 8)
                    ToolLines(rows: rows, palette: palette)
                }
                .padding(.top, 3)
                .padding(.bottom, 13)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .padding(margins)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([shown.spoken(status: status, week: true)] + rows.map(\.spoken)).joined(separator: ". "))
    }
}

/// The app's plate in miniature (the Double bloom): today's bloom, then the numbers' day, who did the work and
/// when with the week's total, and what's left of each tool's week as a centered block. A reinstall reminder, another
/// day's or old numbers, or a silent Mac takes the share line's place.
public struct RhythmLarge: View {
    let snapshot: WidgetSnapshot
    let look: RhythmLook
    let installExpires: Date?
    let now: Date?
    @Environment(\.rhythmMargins) private var margins

    public init(snapshot: WidgetSnapshot, look: RhythmLook, installExpires: Date? = nil, now: Date? = nil) {
        self.snapshot = snapshot
        self.look = look
        self.installExpires = installExpires
        self.now = now
    }

    /// The bloom's side, as in the Figma file. It gives up what the lines under it need at a larger text size or on a
    /// smaller iPhone.
    static let bloomSide: CGFloat = 214
    /// The tools' bars, at the Figma file's width.
    static let barWidth: CGFloat = 104

    public var body: some View {
        let palette = look.palette
        let shown = snapshot.shown(at: now)
        let status = snapshot.status(installExpires: installExpires, now: now)
        let rows = UsageRow.rows(snapshot: snapshot, at: now ?? snapshot.asOf)
        VStack(spacing: 0) {
            Bloom(snapshot: shown, palette: palette) { dial in
                CenterLabel(lines: CenterLines(snapshot: shown, status: nil, palette: palette), large: true, dial: dial, palette: palette)
            }
            .frame(maxWidth: Self.bloomSide, maxHeight: Self.bloomSide)
            Text(shown.plateDay).rhythmFont(.dayLarge).foregroundStyle(palette.primary).lineLimit(1).padding(.top, 11)
            ShareLine(snapshot: shown, status: status, palette: palette, week: true).padding(.top, 2)
            ToolLines(rows: rows, palette: palette, bar: Self.barWidth).padding(.top, 20)
        }
        .padding(margins ?? .homeScreen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([shown.spoken(status: status, week: true)] + rows.map(\.spoken)).joined(separator: ". "))
    }
}

/// The Lock Screen's rectangle, which iOS draws in one color: the day's total, today's hours as a strip of cells, and
/// who did the work and when, or a reminder. At a large text size the busiest hour gives way to the share.
public struct RhythmRectangular: View {
    let snapshot: WidgetSnapshot
    let look: RhythmLook
    let installExpires: Date?
    let now: Date?
    @Environment(\.rhythmMargins) private var margins

    public init(snapshot: WidgetSnapshot, look: RhythmLook, installExpires: Date? = nil, now: Date? = nil) {
        self.snapshot = snapshot
        self.look = look
        self.installExpires = installExpires
        self.now = now
    }

    public var body: some View {
        let palette = look.palette
        let shown = snapshot.shown(at: now)
        let today = shown.today
        let status = snapshot.status(installExpires: installExpires, now: now)
        VStack(alignment: .leading, spacing: 5) {
            Text("\(TokenCount.short(today.total)) tokens").rhythmFont(.lockTitle).foregroundStyle(palette.primary)
            HStack(spacing: 1.5) {
                ForEach(0..<24, id: \.self) { hour in
                    RoundedRectangle(cornerRadius: 2.5).fill(palette.heat(today.hours[hour], level: shown.level(today.hours[hour].total)))
                }
            }
            .frame(height: 10)
            ViewThatFits(in: .horizontal) {
                Text(status?.line ?? shown.todayLine).minimumScaleFactor(1)
                Text(status?.line ?? today.share)
            }
            .rhythmFont(.lockBody)
            .foregroundStyle(palette.secondary)
        }
        .lineLimit(1)
        .padding(margins ?? .lockScreen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spoken(status: status))
    }
}

/// What the widget says beyond the numbers, most urgent first: a reinstall reminder in the free profile's last two days,
/// then numbers from another day, then numbers more than an hour old, then any Mac that hasn't reported today. Claude's
/// 5-hour warning is gone because the 5-hour window is no longer tracked.
enum RhythmStatus: Equatable {
    case reinstall(by: String)
    case otherDay(String)
    case old(since: String)
    case silent([String])

    /// One line, in the share line's place and on the Lock Screen.
    var line: String {
        switch self {
        case .reinstall(let day): "Reinstall by \(day)"
        case .otherDay(let day): "\(day)'s numbers"
        case .old(let time): "As of \(time)"
        case .silent(let names): names.count == 1 ? "\(Self.name(names[0])) hasn't reported" : "\(names.count) Macs haven't reported"
        }
    }

    func color(_ palette: RhythmPalette) -> Color {
        switch self {
        case .reinstall, .otherDay, .old: palette.primary
        case .silent: palette.secondary
        }
    }

    static func name(_ machine: String) -> String {
        switch machine {
        case "macbook": "MacBook"
        case "mini": "Mac mini"
        default: machine
        }
    }
}

/// Who did the day's work and when it peaked, "all Claude · busiest 9 PM", with the week's total in the large widget,
/// or the status in its place, which the heatmap's title previously said. A line too long for its room drops the
/// week, then the busiest hour.
struct ShareLine: View {
    let snapshot: WidgetSnapshot
    let status: RhythmStatus?
    let palette: RhythmPalette
    /// Whether the line ends with the seven days' total: "· 10B this week".
    var week = false

    var body: some View {
        if let status {
            Text(status.line).rhythmFont(.share).foregroundStyle(status.color(palette)).lineLimit(1)
        } else {
            ViewThatFits(in: .horizontal) {
                if week { Text("\(snapshot.todayLine) · \(snapshot.weekLine)").minimumScaleFactor(1) }
                Text(snapshot.todayLine).minimumScaleFactor(1)
                Text(snapshot.today.share)
            }
            .rhythmFont(.share)
            .foregroundStyle(palette.secondary)
            .lineLimit(1)
        }
    }
}

/// The lines in the bloom's middle.
struct CenterLines {
    var top: String
    var topColor: Color
    var middle: String
    /// Empty unless there's something to say about the numbers themselves.
    var bottom: String
    var bottomColor: Color

    /// The day's total and "tokens", and no share, at Juan's ask: the petals' colors, the key and the
    /// plate's lines say who led, and VoiceOver still hears it. When a reinstall is due, the small widget's middle puts the
    /// date under the total instead; another day's numbers name the day in place of "tokens", and old ones read "as of"
    /// over their time, which fits at 11 points where "as of 2:10 PM" wouldn't. A silent Mac waits for the larger sizes.
    init(snapshot: WidgetSnapshot, status: RhythmStatus?, palette: RhythmPalette) {
        let total = TokenCount.short(snapshot.today.total)
        switch status {
        case .reinstall(let day)?:
            self.init(top: total, topColor: palette.primary, middle: "reinstall", bottom: "by \(day)", bottomColor: palette.primary)
        case .otherDay(let day)?:
            self.init(top: total, topColor: palette.primary, middle: day == "Yesterday" ? "yesterday" : day, bottom: "", bottomColor: palette.tertiary)
        case .old(let time)?:
            self.init(top: total, topColor: palette.primary, middle: "as of", bottom: time, bottomColor: palette.tertiary)
        case .silent?, nil:
            self.init(top: total, topColor: palette.primary, middle: "tokens", bottom: "", bottomColor: palette.tertiary)
        }
    }

    init(top: String, topColor: Color, middle: String, bottom: String, bottomColor: Color) {
        self.top = top
        self.topColor = topColor
        self.middle = middle
        self.bottom = bottom
        self.bottomColor = bottomColor
    }
}

/// The bloom's middle, sized as the Figma file's Center label: Small in the small and medium widgets, Large in the large.
/// Its lines grow with the text size. A line too wide for the middle shrinks rather than touch a petal, the total to 70%
/// and the others to 11 points.
struct CenterLabel: View {
    let lines: CenterLines
    let large: Bool
    let dial: BloomGeometry
    let palette: RhythmPalette
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        let total = large ? RhythmType.totalLarge : .totalSmall
        let line = RhythmType.unit.scale(at: dynamicType)
        VStack(spacing: 0) {
            Text(lines.top)
                .rhythmFont(total)
                .foregroundStyle(lines.topColor)
                .frame(height: (large ? 34 : 26) * total.scale(at: dynamicType))
            Text(lines.middle).rhythmFont(.unit).foregroundStyle(palette.secondary).frame(height: 13 * line)
            if !lines.bottom.isEmpty {
                Text(lines.bottom).rhythmFont(.share).foregroundStyle(lines.bottomColor).frame(height: 13 * line)
            }
        }
        .lineLimit(1)
        .frame(maxWidth: dial.labelWidth)
    }
}

/// How current a snapshot's numbers are at the moment shown.
enum Freshness: Equatable {
    /// Today's, at most an hour old: the dot moves on to the moment's hour.
    case current
    /// Today's but older, from the time given: the dot stays at it, so the hours since never look quiet.
    case old(since: String)
    /// Another day's, "Yesterday" or "Oct 28": the dot stays at their last hour, off today's clock.
    case otherDay(String)
}

extension WidgetSnapshot {
    var clock: LocalClock { LocalClock(TimeZone(identifier: timeZone) ?? .current) }
    var nowHour: Int { clock.dayAndHour(asOf).hour }

    /// The hub publishes every 15 minutes and the widget asks every 30 (`RefreshPlan`), so numbers more than an hour old
    /// mean the phone hasn't reached the mini, or iOS hasn't asked.
    func freshness(at now: Date?) -> Freshness {
        guard let now else { return .current }
        let today = clock.dayAndHour(now).date
        if date < today {
            var style = Date.FormatStyle.dateTime.month(.abbreviated).day().locale(Locale(identifier: "en_US"))
            style.timeZone = clock.timeZone
            return .otherDay(date == clock.days(endingAt: today, count: 2)[0] ? "Yesterday" : clock.time(on: date, hour: 12).formatted(style))
        }
        return now.timeIntervalSince(asOf) > 3600 ? .old(since: timeLabel(asOf)) : .current
    }

    /// "2:10 PM" in the snapshot's own time zone, spelled out so it never carries the formatter's narrow space.
    func timeLabel(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = clock.timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let hour = parts.hour ?? 0
        return "\(hour % 12 == 0 ? 12 : hour % 12):\(String(format: "%02d", parts.minute ?? 0)) \(hour < 12 ? "AM" : "PM")"
    }

    /// The snapshot as drawn at `now`: while its numbers are current the dot moves on to now; otherwise it stays at their
    /// own time.
    func shown(at now: Date?) -> WidgetSnapshot {
        guard let now, freshness(at: now) == .current else { return self }
        var moved = self
        moved.asOf = max(asOf, now)
        return moved
    }

    func status(installExpires: Date?, now: Date? = nil) -> RhythmStatus? {
        if let day = InstallExpiry.due(expires: installExpires, asOf: now ?? asOf, timeZone: clock.timeZone) { return .reinstall(by: day) }
        switch freshness(at: now) {
        case .otherDay(let day): return .otherDay(day)
        case .old(let time): return .old(since: time)
        case .current:
            let silent = silentMachines(clock: clock)
            return silent.isEmpty ? nil : .silent(silent)
        }
    }

    /// "all Claude · busiest 4 PM", or "quiet so far".
    var todayLine: String {
        guard let peak = today.peakHour else { return "quiet so far" }
        return "\(today.share) · busiest \(hourLabel(peak))"
    }

    /// "10B this week": the seven days' tokens, the numbers' day's included.
    var weekLine: String { "\(TokenCount.short(days.reduce(0) { $0 + $1.total })) this week" }

    /// What VoiceOver reads, with the counts in words so it doesn't spell "B". Another day's numbers say whose day they
    /// are in place of "today".
    func spoken(status: RhythmStatus?, week: Bool = false) -> String {
        let day = if case .otherDay(let name)? = status { name == "Yesterday" ? "yesterday" : "on \(name)" } else { "today" }
        var parts = ["\(spokenCount(today.total)) tokens \(day)", today.share]
        if let peak = today.peakHour { parts.append("busiest \(hourLabel(peak))") }
        if week { parts.append("\(spokenCount(days.reduce(0) { $0 + $1.total })) in the last 7 days") }
        switch status {
        case .otherDay?, nil: break
        case let status?: parts.append(status.line)
        }
        return parts.joined(separator: ", ")
    }
}

/// "1.1 billion" for 1.1B.
func spokenCount(_ tokens: Int) -> String {
    let short = TokenCount.short(tokens)
    let words = ["K": " thousand", "M": " million", "B": " billion", "T": " trillion"]
    guard let unit = short.last.flatMap({ words[String($0)] }) else { return short }
    return short.dropLast() + unit
}

/// "6 PM", "Noon", "12 AM".
nonisolated func hourLabel(_ hour: Int) -> String {
    switch hour {
    case 0: "12 AM"
    case 12: "Noon"
    case ..<12: "\(hour) AM"
    default: "\(hour - 12) PM"
    }
}
