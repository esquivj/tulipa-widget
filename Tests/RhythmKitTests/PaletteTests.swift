import Foundation
import SwiftUI
import Testing
import TokenLedger
@testable import RhythmKit

/// Nocturne on the widgets: Claude's and Codex's cells stay readable on the blush and on the plum.
struct PaletteTests {
    /// Full strength is a chart mark, so it needs 3:1 against the ground. Each level, from the empty cell up, sits at least
    /// 3.5 apart from the next in OKLab (×100), where about 2 is the least a person can tell apart.
    @Test(arguments: [RhythmLook.light, .dark])
    func `each heat level stands apart from the next, and full strength stands 3:1 off the ground`(look: RhythmLook) {
        let palette = look.palette
        let ground = SRGB(palette.surface)
        for brand in [WidgetSnapshot.Brand.claude, .codex] {
            let full = SRGB(palette.color(brand))
            #expect(full.contrast(with: ground) >= 3, "\(brand) in \(look)")
            let cells = [SRGB(palette.empty)] + RhythmPalette.levelOpacity.dropFirst().map { full.over(ground, opacity: $0) }
            for (lower, higher) in zip(cells, cells.dropFirst()) {
                #expect(lower.distance(to: higher) >= 3.5, "\(brand) in \(look)")
            }
        }
    }

    /// The Week widget's days before are the ink at half their heat strength, so they stay quieter than today,
    /// yet each level still sits apart from the next, from the empty cell up: on the blush, the plum and, as opaque
    /// grays, the Lock Screen.
    @Test(arguments: [RhythmLook.light, .dark, .vibrant])
    func `each of the days before's levels stands apart from the next`(look: RhythmLook) {
        let palette = look.palette
        let ground = look.ground.map(SRGB.init) ?? SRGB(r: 0, g: 0, b: 0)
        let ink = SRGB(palette.primary)
        let cells = [SRGB(palette.empty)] + (1...6).map { level in
            look == .vibrant ? SRGB(palette.past(level: level)) : ink.over(ground, opacity: RhythmPalette.levelOpacity[level] * RhythmPalette.pastStrength)
        }
        for (lower, higher) in zip(cells, cells.dropFirst()) {
            #expect(lower.distance(to: higher) >= 3.5, "\(look)")
        }
    }

    /// The six days before draw under the petals at Juan's cap, so even all six together stay light, and
    /// tinted keeps them as an opacity of its one ink.
    @Test(arguments: [RhythmLook.light, .dark, .accented(tint: nil)])
    func `each day's layer is the ink at 5%, so all six together stay near a quarter`(look: RhythmLook) {
        let palette = look.palette
        let layer = palette.layer.resolve(in: EnvironmentValues()), ink = palette.primary.resolve(in: EnvironmentValues())
        #expect(abs(Double(layer.opacity) - 0.05) < 0.001)
        #expect(layer.red == ink.red && layer.green == ink.green && layer.blue == ink.blue)
        #expect(1 - pow(1 - RhythmPalette.layerStrength, 6) < 0.27)
    }
}

/// A color's sRGB components, for the WCAG contrast ratio and OKLab distances.
private struct SRGB {
    let r: Double, g: Double, b: Double

    init(_ color: Color) {
        let resolved = color.resolve(in: EnvironmentValues())
        (r, g, b) = (Double(resolved.red), Double(resolved.green), Double(resolved.blue))
    }

    init(r: Double, g: Double, b: Double) {
        (self.r, self.g, self.b) = (r, g, b)
    }

    /// This color at `opacity` over `ground`, blended in sRGB as the screen blends it.
    func over(_ ground: SRGB, opacity: Double) -> SRGB {
        SRGB(r: r * opacity + ground.r * (1 - opacity), g: g * opacity + ground.g * (1 - opacity), b: b * opacity + ground.b * (1 - opacity))
    }

    func contrast(with other: SRGB) -> Double {
        let (a, b) = (luminance, other.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// The OKLab distance, ×100.
    func distance(to other: SRGB) -> Double {
        let (a, b) = (oklab, other.oklab)
        return 100 * zip(a, b).map { ($0 - $1) * ($0 - $1) }.reduce(0, +).squareRoot()
    }

    private var linear: [Double] { [r, g, b].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) } }

    private var luminance: Double {
        let c = linear
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
    }

    private var oklab: [Double] {
        let c = linear
        let l = cbrt(0.4122214708 * c[0] + 0.5363325363 * c[1] + 0.0514459929 * c[2])
        let m = cbrt(0.2119034982 * c[0] + 0.6806995451 * c[1] + 0.1073969566 * c[2])
        let s = cbrt(0.0883024619 * c[0] + 0.2817188376 * c[1] + 0.6299787005 * c[2])
        return [0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s]
    }
}
