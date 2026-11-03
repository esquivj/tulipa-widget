import SwiftUI
import TokenLedger

/// The app's plate in Juan's pick from the second round, Nocturne: a flat ground, Queen of Night plum in dark and a
/// petal blush in light, and no blotch, with the typical day drawn as a pencil line, so the petals are the only mass of
/// color. Its colors are the widgets' (`RhythmLook`), one palette for both, so the app and the widgets can't
/// drift apart; only the sheet the Widgets page sits on is the plate's own (Figma's Tulipa Plate variables).
public enum PlateLook: Hashable, Sendable {
    case light, dark

    var palette: RhythmPalette { (self == .dark ? RhythmLook.dark : RhythmLook.light).palette }

    public var ground: Color { palette.surface }
    public var sheet: Color { Color(hex: self == .dark ? 0x2E1D34 : 0xFBF4F1) }
    public var ink: Color { palette.primary }
    public var secondary: Color { palette.secondary }
}

/// The Figma file's Tulipa/Plate and Tulipa/Sheet text styles, in Juan's two families: Geist Serif for the
/// plate's words and its total, SF Pro Rounded for the smallest. Geist Serif has one weight and no italic, so the day,
/// the tools' names and the notes stand upright. Each size grows with Dynamic Type from the text style named.
public enum PlateType {
    static let serif = "GeistSerif-Regular"
    /// The day under the bloom.
    static let caption = Font.custom(serif, size: 33, relativeTo: .title)
    static let total = Font.custom(serif, size: 50, relativeTo: .largeTitle)
    static let legend = Font.custom(serif, size: 18, relativeTo: .body)
    static let legendTool = legend
    static let note = Font.custom(serif, size: 15, relativeTo: .subheadline)
    static let link = Font.custom(serif, size: 19, relativeTo: .body)
    static let small = Font.system(.footnote, design: .rounded)
    public static let sheetTitle = Font.custom(serif, size: 30, relativeTo: .title)
    static let sheetName = Font.custom(serif, size: 21, relativeTo: .title3)
    static let sheetBody = Font.system(.subheadline, design: .rounded)
}

/// One tool's line under the plate's rule: what's left of its week and the day it resets, or when it's back.
struct PlateLine: Equatable {
    let tool: PetalTool
    let value: String
    let resets: String?
}

/// A day as the plate writes it: "Saturday, 31 October".
func plateDay(_ date: Date, in timeZone: TimeZone) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US")
    formatter.timeZone = timeZone
    formatter.dateFormat = "EEEE, d MMMM"
    return formatter.string(from: date)
}

extension WidgetSnapshot {
    /// The numbers' day, so saved numbers and another day's name their own.
    var plateDay: String { RhythmKit.plateDay(clock.time(on: date, hour: 12), in: clock.timeZone) }

    /// Each tool's line, from the same readings as the Usage Left widget, with the weekdays spelled out.
    func plateLines(at now: Date) -> [PlateLine] {
        UsageRow.rows(snapshot: self, at: now, weekday: .wide).map { row in
            switch row.state {
            case .left(_, let percent, let resets): PlateLine(tool: row.tool, value: "\(percent) left", resets: resets.isEmpty ? nil : "resets \(resets)")
            case .out(let until, _): PlateLine(tool: row.tool, value: "out until \(until ?? "it resets")", resets: nil)
            case .unknown: PlateLine(tool: row.tool, value: "no reading yet", resets: nil)
            }
        }
    }

    /// When the numbers were last updated, that they're the saved ones when the phone can't reach the mini, and each
    /// Mac that hasn't reported since the numbers' day began.
    func plateNotes(at now: Date, saved: Bool) -> [String] {
        var notes = ["Last updated \(dayWords(asOf, at: now)) \(timeLabel(asOf))."]
        if saved { notes.append("Your phone can’t reach the Mac mini, so these are the saved numbers.") }
        for name in silentMachines(clock: clock) {
            let machine = RhythmStatus.name(name)
            if let last = machines.first(where: { $0.name == name })?.lastReport {
                notes.append("The \(machine) last reported \(dayWords(last, at: now)) \(timeLabel(last)).")
            } else {
                notes.append("The \(machine) hasn’t reported yet.")
            }
        }
        return notes
    }

    /// "at" for a time today, "yesterday at", or the weekday: "Friday at".
    private func dayWords(_ date: Date, at now: Date) -> String {
        let day = clock.dayAndHour(date).date, today = clock.dayAndHour(now).date
        if day == today { return "at" }
        if day == clock.days(endingAt: today, count: 2)[0] { return "yesterday at" }
        var style = Date.FormatStyle.dateTime.weekday(.wide).locale(Locale(identifier: "en_US"))
        style.timeZone = clock.timeZone
        return "\(date.formatted(style)) at"
    }
}

/// The app's one screen: today's bloom as a botanical plate. Under the bloom, the numbers' day, then a
/// centered block of one line per tool for what's left of its week, every line starting at the same edge, and
/// when the numbers were last updated. It judges its numbers at `now` as the widget does (`Freshness`), and `saved` says
/// the phone couldn't reach the mini, so these are the cached ones.
public struct RhythmPlate: View {
    let snapshot: WidgetSnapshot
    let look: PlateLook
    let now: Date
    let saved: Bool

    public init(snapshot: WidgetSnapshot, look: PlateLook, now: Date, saved: Bool = false) {
        self.snapshot = snapshot
        self.look = look
        self.now = now
        self.saved = saved
    }

    public var body: some View {
        let palette = look.palette
        let shown = snapshot.shown(at: now)
        let status = snapshot.status(installExpires: nil, now: now)
        VStack(spacing: 0) {
            Bloom(snapshot: shown, palette: palette, pencil: 0.75, hours: .around(PlateType.small)) { dial in
                PlateHeart(lines: CenterLines(snapshot: shown, status: status, palette: palette), dial: dial, palette: palette)
            }
            .frame(maxWidth: 372)
            .padding(.top, 70)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(shown.spoken(status: status))
            DayLine(snapshot: shown, palette: palette).padding(.top, 30)
            PlateDay(day: shown.plateDay, palette: palette).padding(.top, 24)
            PlateRule(palette: palette).padding(.top, 30)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(shown.plateLines(at: now), id: \.tool) { line in
                    HStack(spacing: 9) {
                        ToolMark(line.tool, palette: palette).frame(width: 14, height: 14)
                        Text("\(Text(line.tool.name).font(PlateType.legendTool))  \(Text(line.value))\(Text(line.resets.map { " · \($0)" } ?? "").foregroundStyle(palette.secondary))")
                            .font(PlateType.legend).foregroundStyle(palette.primary)
                    }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.top, 21)
            // The notes read the snapshot as the hub published it, since `shown` moves `asOf` on to now.
            VStack(spacing: 2) {
                ForEach(snapshot.plateNotes(at: now, saved: saved), id: \.self) { Text($0) }
            }
            .font(PlateType.note).foregroundStyle(palette.secondary)
            .padding(.top, 24)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 34)
    }
}

/// The plate while the phone has no snapshot it can read: an empty dial, today's day and the widget's own words, once.
public struct RhythmPlateWaiting: View {
    let look: PlateLook
    let now: Date

    public init(look: PlateLook, now: Date) {
        self.look = look
        self.now = now
    }

    public var body: some View {
        let palette = look.palette
        VStack(spacing: 0) {
            GeometryReader { proxy in
                let dial = BloomGeometry(side: min(proxy.size.width, proxy.size.height), fullPetal: 1)
                ZStack {
                    Circle().stroke(palette.typical, style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [1.5, 5]))
                        .frame(width: 2 * dial.petalStart, height: 2 * dial.petalStart)
                    HourLabels(dial: dial, font: PlateType.small, color: palette.tertiary)
                    Text("Waiting for\nthe Mac mini").font(.system(.headline, design: .rounded)).foregroundStyle(palette.secondary)
                }
                .frame(width: dial.side, height: dial.side)
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 372)
            .padding(.top, 70)
            PlateDay(day: plateDay(now, in: .current), palette: palette).padding(.top, 24)
            PlateRule(palette: palette).padding(.top, 30)
            Text("Your hours show up once your phone reaches it.").font(PlateType.note).foregroundStyle(palette.secondary).padding(.top, 21)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 34)
    }
}

/// "Widgets ›", at the foot of the plate: it opens the sheet of widget previews.
public struct PlateWidgetsLink: View {
    let look: PlateLook
    let action: () -> Void

    public init(look: PlateLook, action: @escaping () -> Void) {
        self.look = look
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text("Widgets").font(PlateType.link).foregroundStyle(look.ink)
                Image(systemName: "chevron.right").font(.footnote.weight(.medium)).foregroundStyle(look.secondary)
            }
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The bloom's heart on the plate: the widget's own lines (`CenterLines`), with the total in Bodoni.
struct PlateHeart: View {
    let lines: CenterLines
    let dial: BloomGeometry
    let palette: RhythmPalette

    var body: some View {
        VStack(spacing: 0) {
            Text(lines.top).font(PlateType.total).foregroundStyle(lines.topColor)
            Text(lines.middle).font(PlateType.small).foregroundStyle(palette.secondary)
            if !lines.bottom.isEmpty {
                Text(lines.bottom).font(PlateType.small).foregroundStyle(lines.bottomColor).padding(.top, 2)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: dial.labelWidth)
    }
}

/// The day under the bloom, "Saturday, 31 October", in place of Tulipa and a cultivar: plain words for whose
/// numbers these are.
struct PlateDay: View {
    let day: String
    let palette: RhythmPalette

    var body: some View {
        Text(day).font(PlateType.caption).foregroundStyle(palette.primary)
            .lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// Today's 24 hours as one straight line under the bloom, 12a to 12a, each hour in the color of whoever wrote
/// more in it, at the heatmap's strength, and the hour shown marked with the now dot. A straight line reads exact hours
/// fastest; the bloom above stays the picture.
struct DayLine: View {
    let snapshot: WidgetSnapshot
    let palette: RhythmPalette

    var body: some View {
        let today = snapshot.today
        VStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(0..<24, id: \.self) { hour in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(palette.heat(today.hours[hour], level: snapshot.level(today.hours[hour].total)))
                        .overlay(alignment: .top) {
                            if hour == snapshot.nowHour { Circle().fill(palette.now).frame(width: 4, height: 4).offset(y: -8) }
                        }
                }
            }
            .frame(height: 12)
            HStack(spacing: 0) {
                ForEach(Array(["12a", "6a", "12p", "6p", "12a"].enumerated()), id: \.offset) { index, name in
                    if index > 0 { Spacer(minLength: 0) }
                    Text(name).font(PlateType.small).foregroundStyle(palette.tertiary)
                }
            }
        }
        .frame(maxWidth: 300)
        .accessibilityHidden(true)
    }
}

/// The short rule between the plate's day and its lines.
struct PlateRule: View {
    let palette: RhythmPalette

    var body: some View {
        Rectangle().fill(palette.primary.opacity(0.35)).frame(width: 28, height: 1)
    }
}

/// One page of the app's Widgets sheet: a widget as it looks now, its name, where it goes, and how to add it.
/// Tulipa's three sizes, then the Week widget's medium, then the Lock Screen's: Tulipa, Usage Left and the
/// Week widget's rectangle and circle.
public struct RhythmWidgetPage: View {
    public enum Kind: CaseIterable, Hashable, Sendable {
        case small, medium, large, week, lockScreen, usageLeft, weekLockScreen
    }

    let kind: Kind
    let snapshot: WidgetSnapshot?
    let look: PlateLook
    let now: Date

    public init(kind: Kind, snapshot: WidgetSnapshot?, look: PlateLook, now: Date) {
        self.kind = kind
        self.snapshot = snapshot
        self.look = look
        self.now = now
    }

    public var body: some View {
        VStack(spacing: 0) {
            preview.frame(height: 190)
            Text(name).font(PlateType.sheetName).foregroundStyle(look.ink).padding(.top, 14)
            Text(place).font(PlateType.small).foregroundStyle(look.secondary).padding(.top, 2)
            Text(howTo).font(PlateType.sheetBody).foregroundStyle(look.secondary).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
        }
    }

    private var name: String {
        switch kind {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        case .lockScreen: "Tulipa"
        case .usageLeft: "Usage Left"
        case .week, .weekLockScreen: "Week"
        }
    }

    private var place: String {
        switch kind {
        case .small, .medium, .large, .week: "Home Screen"
        case .lockScreen, .usageLeft, .weekLockScreen: "Lock Screen"
        }
    }

    private var howTo: String {
        switch kind {
        case .small, .medium, .large: "Touch and hold an empty spot on your Home Screen, tap Edit, then Add Widget, and search for Tulipa."
        case .week: "Touch and hold an empty spot on your Home Screen, tap Edit, then Add Widget, search for Tulipa, and swipe to Week."
        case .lockScreen, .usageLeft, .weekLockScreen: "Touch and hold your Lock Screen, tap Customize, then tap the space under the time and choose \(name)."
        }
    }

    /// The widget at its own size, scaled down only when it's taller than the page allows.
    @ViewBuilder private var preview: some View {
        let widgetLook: RhythmLook = look == .dark ? .dark : .light
        switch kind {
        case .small: card(170, 170, snapshot.map { RhythmSmall(snapshot: $0, look: widgetLook, now: now) })
        case .medium: card(364, 170, snapshot.map { RhythmMedium(snapshot: $0, look: widgetLook, now: now) })
        case .large: card(364, 382, snapshot.map { RhythmLarge(snapshot: $0, look: widgetLook, now: now) })
        case .week: card(364, 170, snapshot.map { RhythmWeekMedium(snapshot: $0, look: widgetLook, now: now) })
        case .lockScreen: wallpaper(snapshot.map { RhythmRectangular(snapshot: $0, look: .vibrant, now: now) })
        case .usageLeft: wallpaper(snapshot.map { RhythmUsageLeft(snapshot: $0, look: .vibrant, now: now) })
        case .weekLockScreen:
            // The rectangle and the circle side by side, as they sit under the time.
            wallpaper(snapshot.map { snapshot in
                HStack(spacing: 20) {
                    RhythmWeekRectangular(snapshot: snapshot, look: .vibrant, now: now).frame(width: 172)
                    RhythmWeekCircular(snapshot: snapshot, look: .vibrant, now: now).frame(width: 76)
                }
            }, width: 268)
        }
    }

    private func card(_ width: CGFloat, _ height: CGFloat, _ widget: (some View)?) -> some View {
        let scale = min(1, 190 / height)
        return Group {
            if let widget { widget } else { RhythmWaiting(size: width > 200 ? .wide : .small, look: look == .dark ? .dark : .light) }
        }
        .frame(width: width, height: height)
        .background(RhythmBackground())
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .scaleEffect(scale)
        .frame(width: width * scale, height: height * scale)
    }

    /// The Lock Screen widgets on a wallpaper, since they're drawn for one: Nocturne's plum, nearer black on the dark sheet
    /// so it still stands apart. Their grays pass through a stand-in for the system's material.
    private func wallpaper(_ widget: (some View)?, width: CGFloat = 172) -> some View {
        Group {
            if let widget { widget } else { RhythmWaiting(size: .rectangular, look: .vibrant) }
        }
        .vibrantPreview(onLight: false)
        .frame(width: width, height: 76)
        .frame(width: width + 32, height: 112)
        .background(look == .dark ? Color(hex: 0x120A15) : PlateLook.dark.ground)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
