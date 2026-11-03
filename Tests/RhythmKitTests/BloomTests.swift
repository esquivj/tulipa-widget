import Foundation
import SwiftUI
import Testing
import TokenLedger
@testable import RhythmKit

struct BloomTests {
    /// The widgets' blooms fill their frames, so their dials shrink to name 12a, 6a, 12p and 6p inside them: the
    /// small widget's, the medium's and the large's, at the default text size and at xLarge, the largest they grow to.
    @Test(arguments: [148.0, 138, 214])
    func `a widget's dial names its hours inside its frame, and the plate's keeps its whole side`(side: CGFloat) {
        for size in [DynamicTypeSize.large, .xLarge] {
            let dial = BloomGeometry(side: HourNames.within.dialSide(in: side, at: size), fullPetal: 1)
            let glyphsEnd = dial.outer + HourLabels.gap * dial.unit + HourNames.room(at: size)
            #expect(abs(glyphsEnd - side / 2) < 0.001)
            #expect(dial.side < side && dial.side > 0.8 * side)
        }
        #expect(HourNames.around(.body).dialSide(in: side, at: .large) == side)
    }

    @Test func `tools that share an hour fan across its slot, Grok's on its own scale, and a lone tool keeps the slot`() {
        let dial = BloomGeometry(side: 150, fullPetal: 100, grokFullPetal: 4)
        let petals = dial.petals(tokens: WidgetSnapshot.Hour(claude: 36, codex: 100), grok: 1)
        #expect(petals.map(\.tool) == [.claude, .codex, .grok])
        #expect(abs(petals[1].reach - dial.outer) < 0.001)
        #expect(abs(petals[2].reach - (dial.petalStart + 0.5 * (dial.outer - dial.petalStart))) < 0.001)
        // Three equal places, 0.04 of an hour apart, from 0.12 to 0.88.
        #expect(abs(petals[0].from - 0.12) < 1e-9 && abs(petals[2].to - 0.88) < 1e-9)
        #expect(abs(petals[1].from - petals[0].to - 0.04) < 1e-9)
        #expect(abs((petals[0].to - petals[0].from) - (petals[2].to - petals[2].from)) < 1e-9)
        let alone = dial.petals(tokens: WidgetSnapshot.Hour(claude: 36, codex: 0), grok: 0)
        #expect(alone.count == 1 && abs(alone[0].from - 0.12) < 1e-9 && abs(alone[0].to - 0.88) < 1e-9)
        #expect(dial.petals(tokens: .quiet, grok: 0).isEmpty)
        #expect(dial.petals(tokens: .quiet, grok: 9).map(\.tool) == [.grok])
    }

    @Test func `a tepal's tip lands exactly on its value, and no part of it reaches farther`() {
        let dial = BloomGeometry(side: 150, fullPetal: 100)
        let reach = dial.length(49)
        let path = Tepal(dial: dial, from: 9.12, to: 9.88, reach: reach).path(in: CGRect(x: 0, y: 0, width: 150, height: 150))
        var farthest: CGFloat = 0
        path.forEach { element in
            let points: [CGPoint] = switch element {
            case .move(to: let p), .line(to: let p): [p]
            case .quadCurve(to: let p, control: let c): [p, c]
            case .curve(to: let p, control1: let c1, control2: let c2): [p, c1, c2]
            case .closeSubpath: []
            }
            for p in points { farthest = max(farthest, hypot(p.x - dial.center.x, p.y - dial.center.y)) }
        }
        #expect(abs(farthest - reach) < 0.001)
        let tip = dial.point(hour: 9.5, radius: reach * 0.98)
        #expect(path.contains(tip))
    }

    @Test func `a day's layer runs through each hour's length, between the petals' start and the rim, with the middle cut out`() {
        let dial = BloomGeometry(side: 150, fullPetal: 100)
        let totals = (0..<24).map { [0, 0, 100, 400, 25, 0][$0 % 6] }
        let path = DaySilhouette(dial: dial, totals: totals).path(in: CGRect(x: 0, y: 0, width: 150, height: 150))
        var points: [CGPoint] = []
        path.forEach { element in
            switch element {
            case .move(to: let p), .line(to: let p): points.append(p)
            default: break
            }
        }
        let near = { (target: CGPoint) in points.contains { hypot($0.x - target.x, $0.y - target.y) < 0.001 } }
        // At each busy hour's middle the outline is as far out as a petal for its tokens.
        for (hour, total) in totals.enumerated() where total > 0 {
            #expect(near(dial.point(hour: Double(hour) + 0.5, radius: dial.length(Double(total)))))
        }
        let radius = { (p: CGPoint) in hypot(p.x - dial.center.x, p.y - dial.center.y) }
        #expect(points.allSatisfy { radius($0) >= dial.petalStart - 0.001 && radius($0) <= dial.outer + 0.001 })
        // A quiet stretch has no edge along the middle's, and filled even-odd the middle is clean ground, a busy hour is
        // covered and a quiet one isn't.
        #expect(!near(dial.point(hour: 0.5, radius: dial.petalStart)))
        #expect(!path.contains(dial.center, eoFill: true))
        #expect(path.contains(dial.point(hour: 3.5, radius: (dial.petalStart + dial.outer) / 2), eoFill: true))
        #expect(!path.contains(dial.point(hour: 0.5, radius: dial.petalStart + 2), eoFill: true))
    }

    @Test func `a quiet day draws no layer, and a day busy round the clock draws a ring`() {
        let dial = BloomGeometry(side: 150, fullPetal: 100)
        let rect = CGRect(x: 0, y: 0, width: 150, height: 150)
        #expect(DaySilhouette(dial: dial, totals: Array(repeating: 0, count: 24)).path(in: rect).isEmpty)
        #expect(DaySilhouette(dial: dial, totals: [1, 2, 3]).path(in: .zero).isEmpty)
        let ring = DaySilhouette(dial: dial, totals: Array(repeating: 100, count: 24)).path(in: rect)
        #expect(!ring.contains(dial.center, eoFill: true))
        for hour in 0..<24 {
            #expect(ring.contains(dial.point(hour: Double(hour), radius: (dial.petalStart + dial.outer) / 2), eoFill: true))
        }
    }

    @Test func `the layers are the six days before the numbers' day, oldest first`() {
        let snapshot = WidgetSnapshot.sample
        #expect(snapshot.daysBefore.count == 6)
        #expect(snapshot.daysBefore.map(\.date) == snapshot.days.dropLast().map(\.date))
        #expect(!snapshot.daysBefore.contains { $0.date == snapshot.date })
    }

    @Test func `noon sits at the top, 6p at the right, midnight at the bottom and 6a at the left`() {
        let dial = BloomGeometry(side: 150, fullPetal: 1)
        let at = { (hour: Double) in dial.point(hour: hour, radius: 10) }
        let center = dial.center
        #expect(abs(at(12).x - center.x) < 1e-9 && at(12).y < center.y)
        #expect(at(18).x > center.x && abs(at(18).y - center.y) < 1e-9)
        #expect(abs(at(0).x - center.x) < 1e-9 && at(0).y > center.y)
        #expect(at(6).x < center.x && abs(at(6).y - center.y) < 1e-9)
    }

    @Test func `the plate caption names the numbers' day, and the small widget shows it only on an empty night`() {
        var snapshot = WidgetSnapshot.sample
        #expect(snapshot.plateDate == "14 October")
        #expect(snapshot.captionFits)
        snapshot.days[snapshot.days.count - 1].hours[2] = WidgetSnapshot.Hour(claude: 5, codex: 0)
        #expect(!snapshot.captionFits)
    }

    @Test func `Grok's full petal is its seven days' 90th-percentile hour, and never under 1%`() {
        let day = { (grok: [Double]) in WidgetSnapshot.Day(date: "2026-10-30", hours: Array(repeating: .quiet, count: 24), grok: grok) }
        var snapshot = WidgetSnapshot.sample
        snapshot.days = [day((1...10).map(Double.init) + [0, 0])]
        #expect(snapshot.grokFullPetal == 9)
        snapshot.days = [day([0.2, 0.5])]
        #expect(snapshot.grokFullPetal == 1)
        snapshot.days = [day([])]
        #expect(snapshot.grokFullPetal == 1)
    }
}
