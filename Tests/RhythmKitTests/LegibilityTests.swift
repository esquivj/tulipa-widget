import SwiftUI
import Testing
import TokenLedger
@testable import RhythmKit

/// Apple's widget guidance: text at 11 points or more, Dynamic Type, the system's margins and opaque grays on
/// the Lock Screen.
struct LegibilityTests {
    static let styles: [(String, RhythmType)] = [
        ("totalSmall", .totalSmall), ("totalLarge", .totalLarge), ("unit", .unit), ("share", .share), ("caption", .caption),
        ("day", .day), ("dayLarge", .dayLarge), ("heading", .heading), ("axis", .axis), ("lockTitle", .lockTitle),
        ("lockBody", .lockBody), ("lockRow", .lockRow),
    ]

    @Test func `at the default text size every style is the Figma file's size, and none is under 11 points`() {
        let sizes = Dictionary(uniqueKeysWithValues: Self.styles.map { ($0.0, $0.1.size(at: .large)) })
        #expect(sizes == ["totalSmall": 22, "totalLarge": 30, "unit": 11, "share": 11, "caption": 12, "day": 15, "dayLarge": 17,
                          "heading": 12, "axis": 11, "lockTitle": 15, "lockBody": 13, "lockRow": 11])
    }

    @Test func `text grows with Dynamic Type up to xLarge and stays there`() {
        #expect(RhythmType.axis.size(at: .xLarge) == 13)
        #expect(RhythmType.heading.size(at: .xLarge) == 14)
        #expect(RhythmType.lockTitle.size(at: .xLarge) == 17)
        #expect(RhythmType.totalSmall.size(at: .xLarge) == 24)
        #expect(RhythmType.dayLarge.size(at: .xLarge) == 19)
        for (_, style) in Self.styles {
            #expect(style.size(at: .accessibility5) == style.size(at: .xLarge))
            #expect(style.size(at: .xSmall) >= 11)
        }
    }

    @Test(arguments: DynamicTypeSize.allCases)
    func `text may shrink to fit, but never below 11 points`(size: DynamicTypeSize) {
        for (_, style) in Self.styles {
            #expect(style.size(at: size) * style.shrink(at: size) >= 11)
        }
        #expect(RhythmType.axis.shrink(at: .large) == 1)
    }

    @Test func `the widgets pad by the system's margins, and the small bloom by Apple's tighter ones`() {
        let system = EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16)
        #expect(EdgeInsets.homeScreen == system)
        #expect(system.graphic == EdgeInsets(top: 11, leading: 11, bottom: 11, trailing: 11))
        #expect(CGSize(width: 364, height: 170).inset(by: system) == CGSize(width: 332, height: 138))
    }

    @Test func `the Lock Screen draws opaque grays, the tinted Home Screen white at an opacity`() {
        let resolved = { (color: Color) in color.resolve(in: EnvironmentValues()) }
        let vibrant = RhythmLook.vibrant.palette
        let colors = [vibrant.primary, vibrant.secondary, vibrant.tertiary, vibrant.caption,
                      vibrant.typical, vibrant.empty, vibrant.now, vibrant.claude, vibrant.codex, vibrant.grok]
            + PetalTool.allCases.map(vibrant.mark)
            + (0...6).flatMap { level in [vibrant.heat(.init(claude: 1, codex: 0), level: level), vibrant.heat(.init(claude: 0, codex: 1), level: level)] }
        for color in colors.map(resolved) {
            #expect(color.opacity == 1)
            #expect(color.red == color.green && color.green == color.blue)
        }
        #expect(abs(resolved(vibrant.secondary).red - resolved(Color(.sRGB, white: 0.72)).red) < 0.001)
        // Codex's busiest hour is Codex's gray, 70% of Claude's.
        #expect(abs(resolved(vibrant.heat(.init(claude: 0, codex: 1), level: 6)).red - resolved(Color(.sRGB, white: 0.7)).red) < 0.001)
        let tinted = RhythmLook.accented(tint: nil).palette
        #expect(abs(Double(resolved(tinted.secondary).opacity) - 0.72) < 0.001)
        #expect(abs(Double(resolved(tinted.heat(.init(claude: 0, codex: 1), level: 6)).opacity) - 0.7) < 0.001)
    }
}
