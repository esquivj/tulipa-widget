import SwiftUI
import TokenLedger
import WidgetKit

/// Today on a 24-hour dial with noon at the top, so the day's petals open upward like a tulip in daylight, in
/// Nocturne (Figma's Bloom, Style=Nocturne). Each tool's hour is a needle-tipped tepal whose tip lands
/// exactly on its value: Claude's and Codex's tokens on a square-root scale reaching the rim at the month's
/// 90th-percentile hour. Grok, a share of its weekly limit on its own scale, is a leaf. Tools that share an hour fan
/// side by side across its slot; a lone tool keeps the whole slot. Under the petals, the six days before are
/// translucent layers of the ink (the Double bloom), so the hours kept day after day come out deeper, like a
/// double tulip's inner petals. The dot on the rim is now, and 12p, 6p, 12a and 6a name the hours. There's no blotch,
/// so the petals are the only mass of color. The middle, half the dial's radius, is left for `label`.
struct Bloom<Label: View>: View {
    let snapshot: WidgetSnapshot
    let palette: RhythmPalette
    /// The typical day's pencil line, 0.75 point wide, which only the app's plate draws (Juan's pick): it has
    /// room for the month's line beside the week's layers. The widgets draw none, since their layers say the same from
    /// the real week.
    var pencil: CGFloat?
    var hours = HourNames.within
    @ViewBuilder let label: (BloomGeometry) -> Label
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        GeometryReader { proxy in
            let dial = BloomGeometry(side: hours.dialSide(in: min(proxy.size.width, proxy.size.height), at: dynamicType),
                                     fullPetal: snapshot.fullPetal, grokFullPetal: snapshot.grokFullPetal)
            let today = snapshot.today
            ZStack {
                ForEach(snapshot.daysBefore, id: \.date) { day in
                    DaySilhouette(dial: dial, totals: day.hours.map(\.total)).fill(palette.layer, style: FillStyle(eoFill: true))
                }
                if let pencil {
                    TypicalOutline(dial: dial, typical: snapshot.typicalDay).stroke(palette.typical, lineWidth: pencil)
                }
                ForEach(0..<24, id: \.self) { hour in
                    ForEach(dial.petals(tokens: today.hours[hour], grok: hour < today.grok.count ? today.grok[hour] : 0), id: \.tool) { petal in
                        PetalView(dial: dial, hour: hour, petal: petal, palette: palette)
                    }
                }
                HourLabels(dial: dial, font: hours.font(at: dynamicType), color: palette.tertiary)
                Circle().fill(palette.now)
                    .frame(width: dial.nowDot, height: dial.nowDot)
                    .position(dial.point(hour: Double(snapshot.nowHour) + 0.5, radius: dial.outer + 3.5 * dial.unit))
                label(dial)
            }
            .frame(width: dial.side, height: dial.side)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// The dial's measurements: the Figma component's 150-point frame, scaled to `side`.
struct BloomGeometry {
    let side: CGFloat
    let fullPetal: Int
    /// Grok's petal reaches the rim at this share of its weekly limit in an hour (`WidgetSnapshot.grokFullPetal`).
    var grokFullPetal: Double = 1

    var unit: CGFloat { side / 150 }
    var center: CGPoint { CGPoint(x: side / 2, y: side / 2) }
    /// The rim, where a petal at the month's 90th-percentile hour ends, in the component's units.
    static let rim: CGFloat = 69

    var outer: CGFloat { Self.rim * unit }
    /// Half the dial's radius, so the day's total, "tokens" and the share fit inside.
    var inner: CGFloat { outer / 2 }
    /// Petals start a little outside the middle, so the label never touches them.
    var petalStart: CGFloat { inner + 1.5 * unit }
    var nowDot: CGFloat { 5 * unit }
    /// The widest the label's lines can be and still clear the petals: "reinstall by Oct 18" fits at 11 points.
    var labelWidth: CGFloat { inner * 1.8 }

    /// How far out an hour with `tokens` reaches.
    func length(_ tokens: Double) -> CGFloat {
        tokens <= 0 ? inner : petalStart + CGFloat(min(1, (tokens / Double(max(1, fullPetal))).squareRoot())) * (outer - petalStart)
    }

    /// One hour's petals, Claude, Codex and Grok clockwise. Tools that share the hour fan side by side across its slot,
    /// 0.04 of an hour apart, and a lone tool keeps the whole slot, so every tepal's shape and wash shows. A tool with
    /// nothing that hour has no petal.
    func petals(tokens: WidgetSnapshot.Hour, grok: Double) -> [HourPetal] {
        var reaches: [(tool: PetalTool, reach: CGFloat)] = []
        if tokens.claude > 0 { reaches.append((.claude, length(Double(tokens.claude)))) }
        if tokens.codex > 0 { reaches.append((.codex, length(Double(tokens.codex)))) }
        if grok > 0 { reaches.append((.grok, petalStart + CGFloat(min(1, (grok / grokFullPetal).squareRoot())) * (outer - petalStart))) }
        let gap = 0.04, width = (0.76 - Double(max(0, reaches.count - 1)) * gap) / Double(max(1, reaches.count))
        return reaches.enumerated().map { index, petal in
            let from = 0.12 + Double(index) * (width + gap)
            return HourPetal(tool: petal.tool, reach: petal.reach, from: from, to: from + width)
        }
    }

    /// The direction `hour` points, with noon at the top and the hours running clockwise: 6p at the right, midnight at
    /// the bottom, 6a at the left.
    func angle(hour: Double) -> Double { hour / 24 * 2 * .pi + .pi / 2 }

    /// Where `hour` sits, `radius` from the center.
    func point(hour: Double, radius: CGFloat) -> CGPoint {
        let angle = angle(hour: hour)
        return CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
    }
}

/// Whose petal: Claude's and Codex's measure tokens, Grok's its share of its weekly limit.
public enum PetalTool: Hashable, CaseIterable, Sendable {
    case claude, codex, grok

    /// The tool's name, as the widget writes it.
    public var name: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .grok: "Grok"
        }
    }

    init(_ brand: WidgetSnapshot.Brand) {
        self = brand == .claude ? .claude : .codex
    }
}

struct HourPetal: Equatable {
    let tool: PetalTool
    let reach: CGFloat
    /// Its place within the hour, in hours: 0.12 to 0.88 when it has the hour to itself.
    let from: Double
    let to: Double
}

extension WidgetSnapshot {
    /// Grok's petals reach the rim at the 90th-percentile hour of its rises over the snapshot's seven days, as tokens do
    /// over the month (`fullPetal`), and never below 1% of the weekly limit, so a quiet week's crumbs stay small.
    var grokFullPetal: Double {
        let rises = days.flatMap(\.grok).filter { $0 > 0 }.sorted()
        return rises.isEmpty ? 1 : max(1, rises[Int(0.9 * Double(rises.count - 1))])
    }

    /// The six days before the numbers' day, oldest first, which the bloom draws as layers under its petals.
    var daysBefore: [Day] { Array(days.filter { $0.date < date }.suffix(6)) }
}

/// One petal, washed from a deeper base to the tool's true color, which it keeps from 85% of the way out to the tip.
/// Claude's and Codex's are tepals, Grok's a leaf with its midrib. Where the system tints the widget it's one ink.
struct PetalView: View {
    let dial: BloomGeometry
    let hour: Int
    let petal: HourPetal
    let palette: RhythmPalette

    var body: some View {
        let from = Double(hour) + petal.from, to = Double(hour) + petal.to
        if petal.tool == .grok {
            ZStack {
                Leaf(dial: dial, from: from, to: to, reach: petal.reach).fill(fill).widgetAccentable()
                if let rib = palette.leafRib {
                    LeafRib(dial: dial, from: from, to: to, reach: petal.reach).stroke(rib, lineWidth: 0.5 * dial.unit)
                }
            }
        } else {
            Tepal(dial: dial, from: from, to: to, reach: petal.reach).fill(fill).widgetAccentable()
        }
    }

    private var fill: AnyShapeStyle {
        let tip = palette.color(petal.tool)
        guard !palette.monochrome, let base = palette.wash[petal.tool] else { return AnyShapeStyle(tip) }
        let middle = Double(hour) + (petal.from + petal.to) / 2
        let start = dial.point(hour: middle, radius: dial.petalStart), end = dial.point(hour: middle, radius: petal.reach)
        return AnyShapeStyle(LinearGradient(stops: [.init(color: base.opacity(0.95), location: 0), .init(color: tip, location: 0.85), .init(color: tip, location: 1)],
                                            startPoint: UnitPoint(x: start.x / dial.side, y: start.y / dial.side),
                                            endPoint: UnitPoint(x: end.x / dial.side, y: end.y / dial.side)))
    }
}

/// A needle-tipped tepal across `from`...`to` (hours): broad at its base on the petals' ring, bellying out to about the
/// slot's width halfway up (fuller at Juan's ask), then tapering to a point exactly at `reach`. The shape
/// Ottoman growers prized. At its widest it spans 1.11 of its slot, so fanned petals keep their gap. Its base follows the
/// ring through sampled points, so its direction never depends on arc conventions.
struct Tepal: Shape {
    let dial: BloomGeometry
    let from: Double
    let to: Double
    let reach: CGFloat

    func path(in rect: CGRect) -> Path {
        let width = to - from, length = reach - dial.petalStart
        let at = { (hour: Double, out: CGFloat) in dial.point(hour: hour, radius: dial.petalStart + out * length) }
        var path = Path()
        path.move(to: at(from, 0))
        path.addCurve(to: at((from + to) / 2, 1), control1: at(from - 0.20 * width, 0.42), control2: at(from + 0.18 * width, 0.82))
        path.addCurve(to: at(to, 0), control1: at(to - 0.18 * width, 0.82), control2: at(to + 0.20 * width, 0.42))
        path.addLines((1...4).map { at(to - width * Double($0) / 4, 0) })
        path.closeSubpath()
        return path
    }
}

/// Grok's leaf across `from`...`to`: pointed at both ends along the middle of its place, out to `reach`. A different
/// organ for a different unit: Grok's measure is a share of its weekly limit, not tokens.
struct Leaf: Shape {
    let dial: BloomGeometry
    let from: Double
    let to: Double
    let reach: CGFloat

    func path(in rect: CGRect) -> Path {
        let middle = (from + to) / 2, length = reach - dial.petalStart
        let base = dial.point(hour: middle, radius: dial.petalStart), tip = dial.point(hour: middle, radius: reach)
        let waist = dial.point(hour: middle, radius: dial.petalStart + length / 2)
        let angle = dial.angle(hour: middle)
        let half = min(0.25 * CGFloat((to - from) / 24 * 2 * .pi) * (dial.petalStart + length / 2), 0.16 * length)
        let side = CGPoint(x: -sin(angle) * 2 * half, y: cos(angle) * 2 * half)
        var path = Path()
        path.move(to: base)
        path.addQuadCurve(to: tip, control: CGPoint(x: waist.x + side.x, y: waist.y + side.y))
        path.addQuadCurve(to: base, control: CGPoint(x: waist.x - side.x, y: waist.y - side.y))
        path.closeSubpath()
        return path
    }
}

/// The midrib down Grok's leaf.
struct LeafRib: Shape {
    let dial: BloomGeometry
    let from: Double
    let to: Double
    let reach: CGFloat

    func path(in rect: CGRect) -> Path {
        let middle = (from + to) / 2
        var path = Path()
        path.move(to: dial.point(hour: middle, radius: dial.petalStart))
        path.addLine(to: dial.point(hour: middle, radius: reach))
        return path
    }
}

/// One of the six days before as a layer under today's petals: an outline through each hour's length, as far
/// as a petal for its tokens would reach, with the middle cut out. It's smoothed on the radius rather than on x and y,
/// so it bends around the dial, and kept between where the petals start and the rim. Filled even-odd, today's total
/// sits on the same clean ground the petals leave it. Each busy stretch is its own shape from that ground's edge out, so
/// the quiet hours draw nothing and no edge runs along the middle's, where antialiasing left a trail of specks.
struct DaySilhouette: Shape {
    let dial: BloomGeometry
    /// The day's tokens in each of its 24 hours.
    let totals: [Int]

    /// Points along the outline in each hour.
    static let steps = 8

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard totals.count == 24 else { return path }
        let radii = totals.map { dial.length(Double($0)) }
        // A Catmull-Rom curve through each hour's middle. Where a quiet hour meets a busy one it overshoots, so it's
        // held between the petals' start and the rim.
        let samples = (0..<24 * Self.steps).map { step -> (hour: Double, radius: CGFloat) in
            let index = step / Self.steps, t = CGFloat(step % Self.steps) / CGFloat(Self.steps)
            let r = { (offset: Int) in radii[(index + offset + 24) % 24] }
            let radius = 0.5 * (2 * r(0) + (r(1) - r(-1)) * t + (2 * r(-1) - 5 * r(0) + 4 * r(1) - r(2)) * t * t
                                + (3 * r(0) - r(-1) - 3 * r(1) + r(2)) * t * t * t)
            return (Double(index) + 0.5 + Double(t), min(dial.outer, max(dial.petalStart, radius)))
        }
        let outline = { (index: Int) in dial.point(hour: samples[index].hour, radius: samples[index].radius) }
        let edge = { (index: Int) in dial.point(hour: samples[index].hour, radius: dial.petalStart) }
        guard let quiet = samples.indices.first(where: { samples[$0].radius <= dial.petalStart }) else {
            // Busy all round the clock: the outline, with the middle cut out through the same angles.
            path.addLines(samples.indices.map(outline))
            path.closeSubpath()
            path.addLines(samples.indices.map(edge))
            path.closeSubpath()
            return path
        }
        // From a quiet point, so no stretch wraps past the end: out along each busy stretch and back along the edge.
        var stretch: [Int] = []
        for offset in 1...samples.count {
            let index = (quiet + offset) % samples.count
            if samples[index].radius > dial.petalStart {
                stretch.append(index)
            } else if let first = stretch.first {
                path.move(to: edge((first + samples.count - 1) % samples.count))
                stretch.forEach { path.addLine(to: outline($0)) }
                path.addLine(to: edge(index))
                stretch.reversed().forEach { path.addLine(to: edge($0)) }
                path.closeSubpath()
                stretch = []
            }
        }
        return path
    }
}

/// The month's typical day as a pencil line on the app's plate: one fine closed line through each hour's
/// typical length, smoothed through the points as the Figma file draws it, and no fill to compete with the petals.
struct TypicalOutline: Shape {
    let dial: BloomGeometry
    let typical: [Double]

    func path(in rect: CGRect) -> Path {
        let points = typical.enumerated().map { dial.point(hour: Double($0.offset) + 0.5, radius: dial.length($0.element)) }
        var path = Path()
        guard points.count > 2 else { return path }
        let at = { (index: Int) in points[(index + points.count) % points.count] }
        path.move(to: points[0])
        for index in points.indices {
            let before = at(index - 1), from = at(index), to = at(index + 1), after = at(index + 2)
            path.addCurve(to: to, control1: CGPoint(x: from.x + (to.x - before.x) / 6, y: from.y + (to.y - before.y) / 6),
                          control2: CGPoint(x: to.x - (after.x - from.x) / 6, y: to.y - (after.y - from.y) / 6))
        }
        path.closeSubpath()
        return path
    }
}

/// The dial's four hours named in the words the heatmap's axis uses, where plain ticks were: 12p at the top,
/// 6p at the right, 12a at the bottom and 6a at the left. A 24-hour dial doesn't read as a clock face; named, it reads as
/// the day. Each
/// name starts `gap` units past the rim and grows outward from there, so no size of text reaches a petal, and the line's
/// empty edge keeps its glyphs clear of the now dot, which reaches 6 units past the rim.
struct HourLabels: View {
    static let gap: CGFloat = 3.5

    let dial: BloomGeometry
    let font: Font
    let color: Color

    var body: some View {
        ForEach([(12.0, "12p", Alignment.bottom), (18, "6p", .leading), (0, "12a", .top), (6, "6a", .trailing)], id: \.1) { hour, name, outward in
            Color.clear.frame(width: 0, height: 0)
                .overlay(alignment: outward) { Text(name).font(font).foregroundStyle(color).fixedSize() }
                .position(dial.point(hour: hour, radius: dial.outer + Self.gap * dial.unit))
        }
    }
}

/// Where a dial names its hours.
enum HourNames {
    /// Inside the bloom's frame, in the axis style: the widgets' blooms fill their space, so the dial gives up room.
    case within
    /// Around the frame, in this font: the app's plate has room around its bloom.
    case around(Font)

    func font(at dynamicType: DynamicTypeSize) -> Font {
        switch self {
        case .within: RhythmType.axis.font(at: dynamicType)
        case .around(let font): font
        }
    }

    /// The dial's own side in a square frame of `side` points. Named within the frame, the dial shrinks until each name's
    /// glyphs end at the frame's edge: past the rim by `HourLabels.gap`, then the line's height less its empty top, about
    /// 0.96 of the text size. Across the dial, 6a and 6p are a little wider than that, and reach a point or two past it.
    func dialSide(in side: CGFloat, at dynamicType: DynamicTypeSize) -> CGFloat {
        guard case .within = self else { return side }
        return max(0, side / 2 - Self.room(at: dynamicType)) / (BloomGeometry.rim + HourLabels.gap) * 150
    }

    /// How far the top name's glyphs reach into a frame they're named within: from its top edge to their baseline.
    static func room(at dynamicType: DynamicTypeSize) -> CGFloat { 0.96 * RhythmType.axis.size(at: dynamicType) }
}
