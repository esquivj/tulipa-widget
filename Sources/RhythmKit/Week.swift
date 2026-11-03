import SwiftUI
import TokenLedger
import WidgetKit

// The Week widget, Juan's pick: the heatmap he liked, back as a kind of its own in the Double
// bloom's logic, with hard edges. Each of the seven days is a row of 24 hour cells, oldest first. The six days before
// are the ink at half their heat strength, as the bloom's layers are the ink, and today's row, a little apart, is in
// its tools' colors. Today stops at the hour shown, where the bloom's dot is, so the hours after the last numbers draw
// nothing rather than look quiet. The medium puts today's bloom beside the week, and the large stacks today over it. On
// the Lock Screen the week is the grid in the rectangle and growth rings in the circle. Like Tulipa's sizes, each takes
// the snapshot, the look and the moment shown, and pads by `rhythmMargins`.

/// The week's total over its grid, hours across and days down, today at the bottom. A reinstall reminder, another day's
/// or old numbers, or a silent Mac goes under the total.
public struct RhythmWeekSmall: View {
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
        VStack(alignment: .leading, spacing: 7) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(TokenCount.short(shown.weekTotal)).rhythmFont(.totalSmall).foregroundStyle(palette.primary)
                    Text("this week").rhythmFont(.unit).foregroundStyle(palette.secondary)
                }
                if let status { ShareLine(snapshot: shown, status: status, palette: palette) }
            }
            .lineLimit(1)
            WeekGrid(snapshot: shown, palette: palette, rowHeight: 9, weekdays: false)
        }
        .padding(margins ?? .homeScreen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spokenWeek(status: status))
    }
}

/// Today's bloom beside the week: the week's days and total over its grid, each day named. A reinstall reminder,
/// another day's or old numbers, or a silent Mac goes under the week's days.
public struct RhythmWeekMedium: View {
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
        let margins = margins ?? .homeScreen
        GeometryReader { proxy in
            let content = proxy.size.inset(by: margins)
            let side = max(0, min(content.height, (content.width - 14) / 2))
            HStack(spacing: 14) {
                Bloom(snapshot: shown, palette: palette) { dial in
                    CenterLabel(lines: CenterLines(snapshot: shown, status: nil, palette: palette), large: false, dial: dial, palette: palette)
                }
                .frame(width: side, height: side)
                VStack(alignment: .leading, spacing: 5) {
                    WeekHeading(snapshot: shown, palette: palette, total: TokenCount.short(shown.weekTotal))
                    if let status { ShareLine(snapshot: shown, status: status, palette: palette) }
                    WeekGrid(snapshot: shown, palette: palette, rowHeight: 11)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
            .padding(margins)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spokenWeek(status: status))
    }
}

/// Today over the week. Today's bloom sits beside the numbers' day, who did the work and when, and what's left of each
/// tool's week, as in Tulipa's large; then the week's days and total over its grid, each day named. A reinstall
/// reminder, another day's or old numbers, or a silent Mac takes the share line's place.
public struct RhythmWeekLarge: View {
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

    /// The bloom's side, as in the Figma file.
    static let bloomSide: CGFloat = 150
    /// The lines beside it, centered on it, so the tools' lines end above its 12a.
    static let linesHeight: CGFloat = 132

    public var body: some View {
        let palette = look.palette
        let shown = snapshot.shown(at: now)
        let status = snapshot.status(installExpires: installExpires, now: now)
        let rows = UsageRow.rows(snapshot: snapshot, at: now ?? snapshot.asOf)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                Bloom(snapshot: shown, palette: palette) { dial in
                    CenterLabel(lines: CenterLines(snapshot: shown, status: nil, palette: palette), large: false, dial: dial, palette: palette)
                }
                .frame(width: Self.bloomSide, height: Self.bloomSide)
                VStack(alignment: .leading, spacing: 0) {
                    Text(shown.plateDay).rhythmFont(.day).foregroundStyle(palette.primary).lineLimit(1)
                    ShareLine(snapshot: shown, status: status, palette: palette).padding(.top, 2)
                    Spacer(minLength: 8)
                    ToolLines(rows: rows, palette: palette)
                }
                .frame(maxWidth: .infinity, maxHeight: Self.linesHeight, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 5) {
                WeekHeading(snapshot: shown, palette: palette, total: shown.weekLine)
                WeekGrid(snapshot: shown, palette: palette, rowHeight: 15, gap: 2.5, radius: 2)
            }
        }
        .padding(margins ?? .homeScreen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([shown.spokenWeek(status: status)] + rows.map(\.spoken)).joined(separator: ". "))
    }
}

/// The Lock Screen's rectangle, which iOS draws in one color: the week's total, or the status in its place, over the
/// week's grid, today's row the brightest.
public struct RhythmWeekRectangular: View {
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
        VStack(alignment: .leading, spacing: 5) {
            Text(status?.line ?? "\(TokenCount.short(shown.weekTotal)) this week").rhythmFont(.lockTitle)
                .foregroundStyle(palette.primary).lineLimit(1)
            WeekGrid(snapshot: shown, palette: palette, rowHeight: 5, gap: 1, radius: 1, weekdays: false, axis: false)
        }
        .padding(margins ?? .lockScreen)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spokenWeek(status: status))
    }
}

/// The Lock Screen's circle (growth rings): each day a ring of hour cells around the numbers' day's total, the
/// oldest inside and today outside. Another day's numbers name their weekday in the total's place. The circle has no
/// room for the other statuses: old numbers' ring stops at their hour, and the rectangles and the app say the rest.
public struct RhythmWeekCircular: View {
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
        GrowthRings(snapshot: shown, palette: palette) { dial in
            Text(snapshot.circleMiddle(at: now)).rhythmFont(.lockRow).foregroundStyle(palette.primary).lineLimit(1).frame(maxWidth: 2 * dial.inner)
        }
        .padding(margins ?? .lockScreen)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spokenWeek(status: status))
    }
}

/// The week's days and its total on one line, "25 – 31 October" and "10B". The months shorten to "Oct" where the line
/// doesn't fit, as across two months or at a large text size.
struct WeekHeading: View {
    let snapshot: WidgetSnapshot
    let palette: RhythmPalette
    let total: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                Text(snapshot.weekRange()).minimumScaleFactor(1)
                Text(snapshot.weekRange(abbreviated: true))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(total).fixedSize()
        }
        .rhythmFont(.day)
        .foregroundStyle(palette.primary)
        .lineLimit(1)
    }
}

/// The heatmap with hard edges: a row of 24 hour cells for each of the seven days, oldest first. A row gives up height
/// where the widget has less room, as at a large text size, down from `rowHeight`.
struct WeekGrid: View {
    let snapshot: WidgetSnapshot
    let palette: RhythmPalette
    /// The tallest a row draws.
    let rowHeight: CGFloat
    var gap: CGFloat = 1.5
    var radius: CGFloat = 1.5
    /// Each row's weekday at its left: S, M, T…
    var weekdays = true
    /// 12a, 6a, 12p, 6p and 12a under the cells.
    var axis = true
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        // The weekdays' column is as wide as their widest, W, at the text size: 11 points at the default.
        let letters = weekdays ? RhythmType.axis.size(at: dynamicType) + 4 : 0
        VStack(alignment: .leading, spacing: gap) {
            ForEach(snapshot.days, id: \.date) { day in
                let today = day.date == snapshot.date, drawn = snapshot.hoursDrawn(day)
                HStack(spacing: gap) {
                    ForEach(0..<24, id: \.self) { hour in
                        if drawn.contains(hour) {
                            let cell = HourCell(day: day, hour: hour, in: snapshot)
                            RoundedRectangle(cornerRadius: radius).fill(cell.color(palette)).widgetAccentable(cell.accented)
                        } else {
                            Color.clear
                        }
                    }
                }
                .frame(maxHeight: rowHeight)
                .padding(.leading, letters)
                .overlay(alignment: .leading) {
                    if weekdays {
                        Text(snapshot.weekday(day.date, initial: true)).rhythmFont(.axis)
                            .foregroundStyle(today ? palette.primary : palette.tertiary).fixedSize()
                    }
                }
                // Today's row sits a little apart from the days before.
                .padding(.top, today ? gap + 1.5 : 0)
            }
            if axis { HourAxis(gap: gap, palette: palette).padding(.leading, letters).padding(.top, 1) }
        }
    }
}

/// 12a, 6a, 12p, 6p and 12a under the cells: the middle three centered on their hour's edge, the ends flush.
struct HourAxis: View {
    let gap: CGFloat
    let palette: RhythmPalette
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        GeometryReader { proxy in
            // 24 cells `gap` apart: hour h starts at h(w + gap)/24, and its edge is half a gap before.
            let edge = { (hour: Int) in CGFloat(hour) * (proxy.size.width + gap) / 24 - gap / 2 }
            ZStack(alignment: .topLeading) {
                Text("12a").frame(maxWidth: .infinity, alignment: .leading)
                Text("12a").frame(maxWidth: .infinity, alignment: .trailing)
                ForEach([(6, "6a"), (12, "12p"), (18, "6p")], id: \.0) { hour, label in
                    Text(label).fixedSize().position(x: edge(hour), y: proxy.size.height / 2)
                }
            }
        }
        .rhythmFont(.axis)
        .foregroundStyle(palette.tertiary)
        .frame(height: 13 * RhythmType.axis.scale(at: dynamicType))
    }
}

/// The week as growth rings on the bloom's dial, noon at the top: each day a ring of 24 hour cells from where the
/// petals start to the rim, the oldest inside and today outside, 1.7 times as deep, with a hairline of ground between
/// every cell. The middle is left for `label`. With no hour names or dot to leave room for, the rim is the frame's
/// edge, which gives the middle room for a four-glyph total such as "959M" at 11 points. Cells of one color are one
/// shape, so the circle stays a few shapes.
struct GrowthRings<Label: View>: View {
    let snapshot: WidgetSnapshot
    let palette: RhythmPalette
    @ViewBuilder let label: (BloomGeometry) -> Label

    var body: some View {
        GeometryReader { proxy in
            let dial = Self.dial(in: min(proxy.size.width, proxy.size.height), fullPetal: snapshot.fullPetal)
            ZStack {
                ForEach(Self.layers(snapshot: snapshot, dial: dial), id: \.cell) { layer in
                    layer.path.fill(layer.cell.color(palette)).widgetAccentable(layer.cell.accented)
                }
                label(dial)
            }
            .frame(width: dial.side, height: dial.side)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    /// The bloom's dial whose rim is half a point inside a frame of `side`. Its own frame is larger, and empty past the
    /// rim.
    nonisolated static func dial(in side: CGFloat, fullPetal: Int) -> BloomGeometry {
        BloomGeometry(side: max(0, side / 2 - 0.5) * 150 / BloomGeometry.rim, fullPetal: fullPetal)
    }

    /// Every cell drawn, as one path for each color, in the order the colors first appear.
    nonisolated static func layers(snapshot: WidgetSnapshot, dial: BloomGeometry) -> [(cell: HourCell, path: Path)] {
        guard !snapshot.days.isEmpty else { return [] }
        let gap = max(0.7, 0.75 * dial.unit)
        let weights = snapshot.days.map { $0.date == snapshot.date ? 1.7 : 1.0 }
        let depth = (dial.outer - dial.petalStart - gap * CGFloat(weights.count - 1)) / CGFloat(weights.reduce(0, +))
        var layers: [(cell: HourCell, path: Path)] = [], index: [HourCell: Int] = [:]
        var radius = dial.petalStart
        for (day, weight) in zip(snapshot.days, weights) {
            let inner = radius, outer = radius + depth * CGFloat(weight)
            // The hairline as a share of an hour at the ring's middle.
            let gapHours = Double(gap / ((inner + outer) / 2)) / (2 * .pi) * 24
            for hour in snapshot.hoursDrawn(day) {
                let cell = HourCell(day: day, hour: hour, in: snapshot)
                let sector = sector(dial, from: Double(hour) + gapHours / 2, to: Double(hour + 1) - gapHours / 2, inner: inner, outer: outer)
                if let at = index[cell] {
                    layers[at].path.addPath(sector)
                } else {
                    index[cell] = layers.count
                    layers.append((cell, sector))
                }
            }
            radius = outer + gap
        }
        return layers
    }

    /// The ring between `inner` and `outer` from hour `from` to hour `to`, its arcs through sampled points.
    nonisolated static func sector(_ dial: BloomGeometry, from: Double, to: Double, inner: CGFloat, outer: CGFloat) -> Path {
        let steps = 8
        let outside = (0...steps).map { dial.point(hour: from + (to - from) * Double($0) / Double(steps), radius: outer) }
        let inside = (0...steps).reversed().map { dial.point(hour: from + (to - from) * Double($0) / Double(steps), radius: inner) }
        var path = Path()
        path.addLines(outside + inside)
        path.closeSubpath()
        return path
    }
}

/// What colors an hour's cell: empty with no tokens, a day before at its heat level in the ink, or today's at its level
/// in whoever wrote more that hour.
enum HourCell: Hashable {
    case empty
    case past(level: Int)
    case today(WidgetSnapshot.Brand, level: Int)

    init(day: WidgetSnapshot.Day, hour: Int, in snapshot: WidgetSnapshot) {
        let tokens = day.hours[hour], level = snapshot.level(tokens.total)
        if level == 0 {
            self = .empty
        } else if day.date < snapshot.date {
            self = .past(level: level)
        } else {
            self = .today(tokens.brand, level: level)
        }
    }

    func color(_ palette: RhythmPalette) -> Color {
        switch self {
        case .empty: palette.empty
        case .past(let level): palette.past(level: level)
        case .today(let brand, let level): palette.heat(brand, level: level)
        }
    }

    /// Today's cells take the system's tint on a tinted Home Screen; the days before and the empty cells stay the ink.
    var accented: Bool {
        if case .today = self { true } else { false }
    }
}

extension WidgetSnapshot {
    /// The seven days' tokens, the numbers' day's included.
    var weekTotal: Int { days.reduce(0) { $0 + $1.total } }

    /// The hours a day's row and ring draw: all 24 for the days before, and the numbers' day's up to the hour shown,
    /// where the bloom's dot is, so the hours after its last numbers draw nothing rather than look quiet.
    func hoursDrawn(_ day: Day) -> Range<Int> {
        if day.date < date { return 0..<24 }
        return day.date == date ? 0..<min(24, nowHour + 1) : 0..<0
    }

    /// The days the week shows: "25 – 31 October", or "29 October – 4 November" across two months, and "25 – 31 Oct"
    /// abbreviated. `to` joins them, " to " for VoiceOver.
    func weekRange(abbreviated: Bool = false, to: String = " – ") -> String {
        let first = clock.time(on: days.first?.date ?? date, hour: 12), last = clock.time(on: days.last?.date ?? date, hour: 12)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeZone = clock.timeZone
        let month = abbreviated ? "MMM" : "MMMM"
        formatter.dateFormat = "d \(month)"
        let end = formatter.string(from: last)
        guard first != last else { return end }
        formatter.dateFormat = "M"
        let sameMonth = formatter.string(from: first) == formatter.string(from: last)
        formatter.dateFormat = sameMonth ? "d" : "d \(month)"
        return formatter.string(from: first) + to + end
    }

    /// The Lock Screen circle's middle: the numbers' day's total, or its weekday, "Sat", when they're another day's. It
    /// reads the numbers' freshness, not the status, where a due reinstall outranks another day's numbers.
    func circleMiddle(at now: Date?) -> String {
        if case .otherDay = freshness(at: now) { return weekday(date) }
        return TokenCount.short(today.total)
    }

    /// A day's weekday, "Sat", or its initial, "S".
    func weekday(_ day: String, initial: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeZone = clock.timeZone
        formatter.dateFormat = initial ? "EEEEE" : "EEE"
        return formatter.string(from: clock.time(on: day, hour: 12))
    }

    /// What VoiceOver reads for the Week widget: the week's total and days, then the numbers' day as Tulipa reads it.
    func spokenWeek(status: RhythmStatus?) -> String {
        "\(spokenCount(weekTotal)) tokens from \(weekRange(to: " to ")). \(spoken(status: status))"
    }
}
