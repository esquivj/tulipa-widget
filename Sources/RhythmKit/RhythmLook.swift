import SwiftUI
import TokenLedger

/// How the system will draw the widget. Tinted and clear Home Screens both arrive as `accented`, and the system applies
/// the treatment itself, so the design can't lean on color there. The Lock Screen is always `vibrant`.
public enum RhythmLook: Hashable, Sendable {
    case light
    case dark
    /// `tint` only simulates the system's tint for the contact sheet. The widget passes nil and lets the system tint.
    case accented(tint: Color?)
    /// The Lock Screen, which the system colors for its wallpaper. `vibrantPreview(onLight:)` stands in for that where
    /// there's no system to do it.
    case vibrant

    /// The Rhythm Color variables in the Figma file, mode by mode: Nocturne, the app's plate palette, so the
    /// app and the widgets are one thing. A flat ground, petal blush in light and Queen of Night plum in dark, with the
    /// days before as layers of the ink. Claude's petals deepen to #C4623F on blush, where #D97757 met the
    /// ground at only 2.6:1; its mark keeps its Clay. Accented draws its Tinted mode and vibrant its Vibrant mode: one
    /// ink, with Codex at 70% and Grok at 45% so the three tools still differ by strength, no ground and no washes.
    var palette: RhythmPalette {
        switch self {
        case .light:
            RhythmPalette(claude: Color(hex: 0xC4623F), codex: Color(hex: 0x2F7BBF), grok: Color(hex: 0x10A37F),
                          wash: [.claude: Color(hex: 0xA9533A), .codex: Color(hex: 0x22588C), .grok: Color(hex: 0x0B6E56)],
                          surface: Color(hex: 0xF5E8E4), typical: Color(hex: 0x2A1B2D).opacity(0.3), empty: Color(hex: 0xE5D8D5),
                          leafRib: Color(hex: 0xD7F3E8).opacity(0.6), now: Color(hex: 0x2A1B2D),
                          primary: Color(hex: 0x2A1B2D), secondary: Color(hex: 0x6F5B6B),
                          tertiary: Color(hex: 0x6F5B6B), caption: Color(hex: 0x6F5B6B), marks: RhythmPalette.fileMarks(dark: false), monochrome: false)
        case .dark:
            RhythmPalette(claude: Color(hex: 0xE8896A), codex: Color(hex: 0x6DA7DC), grok: Color(hex: 0x42C9A0),
                          wash: [.claude: Color(hex: 0x93452F), .codex: Color(hex: 0x2B5C8E), .grok: Color(hex: 0x15735A)],
                          surface: Color(hex: 0x24152A), typical: Color(hex: 0xF6EAF0).opacity(0.28), empty: Color(hex: 0x35263A),
                          leafRib: Color(hex: 0x7FD6BC).opacity(0.6), now: Color(hex: 0xF6EAF0),
                          primary: Color(hex: 0xF6EAF0), secondary: Color(hex: 0xC9B4C6),
                          tertiary: Color(hex: 0xC9B4C6), caption: Color(hex: 0xC9B4C6), marks: RhythmPalette.fileMarks(dark: true), monochrome: false)
        case .accented(let tint):
            RhythmPalette(ink: { Color.white.opacity($0) }, brand: { (tint ?? .white).opacity($0) }, surface: .black.opacity(0.32))
        case .vibrant:
            RhythmPalette(ink: { Color(.sRGB, white: $0) }, brand: { Color(.sRGB, white: $0) }, surface: .clear)
        }
    }
}

/// Named as in the Figma file. Claude's coral, Codex's blue (CodexBar's own teal sat too close to Grok's green) and
/// Grok's green pass the palette checks in light and dark.
struct RhythmPalette {
    let claude: Color
    let codex: Color
    let grok: Color
    /// Each petal's wash at its base, deepening toward the middle; the tip keeps the tool's true color.
    let wash: [PetalTool: Color]
    /// The widget's flat ground (Figma's surface/widget).
    let surface: Color
    /// The typical day's pencil line on the app's plate, and the empty part of every week-left bar.
    let typical: Color
    let empty: Color
    /// The midrib down Grok's leaf.
    let leafRib: Color?
    let now: Color
    let primary: Color
    let secondary: Color
    let tertiary: Color
    /// The plate caption, under the large bloom and in the small widget's corner.
    let caption: Color
    /// Each tool's mark (`ToolMark`): in its own file's colors on light and dark, in the one ink when tinted.
    let marks: [PetalTool: Color]
    let monochrome: Bool
    /// How the one-ink modes draw a strength of the data's ink (`init(ink:brand:surface:)`). Nil in color.
    let strength: (@Sendable (Double) -> Color)?
    /// How the one-ink modes draw a strength of the ink itself, for what isn't data in a tool's color: the Week
    /// widget's days before. Nil in color.
    let ink: (@Sendable (Double) -> Color)?

    /// Heat levels 1 to 6 as strengths of the hour's brand. Level 0 is drawn as an empty cell.
    static let levelOpacity: [Double] = [0, 0.28, 0.42, 0.58, 0.74, 0.88, 1]
    /// Each tool's strength of the one ink, so the three tools still differ where the widget has one color.
    static let inkStrength: [PetalTool: Double] = [.claude: 1, .codex: 0.7, .grok: 0.45]

    /// The marks' colors in their files (docs/marks), Figma's mark/* variables: Claude's Clay on both, and OpenAI's and
    /// Grok's black on light (Grok's is #0A0A0A) and white on dark. Never the petal colors.
    static let markHex: [PetalTool: (light: UInt32, dark: UInt32)] = [
        .claude: (0xD97757, 0xD97757), .codex: (0x000000, 0xFFFFFF), .grok: (0x0A0A0A, 0xFFFFFF),
    ]

    static func fileMarks(dark: Bool) -> [PetalTool: Color] {
        markHex.mapValues { Color(hex: dark ? $0.dark : $0.light) }
    }

    init(claude: Color, codex: Color, grok: Color, wash: [PetalTool: Color], surface: Color, typical: Color, empty: Color,
         leafRib: Color?, now: Color, primary: Color, secondary: Color, tertiary: Color,
         caption: Color, marks: [PetalTool: Color], monochrome: Bool, strength: (@Sendable (Double) -> Color)? = nil,
         ink: (@Sendable (Double) -> Color)? = nil) {
        self.claude = claude
        self.codex = codex
        self.grok = grok
        self.wash = wash
        self.surface = surface
        self.typical = typical
        self.empty = empty
        self.leafRib = leafRib
        self.now = now
        self.primary = primary
        self.secondary = secondary
        self.tertiary = tertiary
        self.caption = caption
        self.marks = marks
        self.monochrome = monochrome
        self.strength = strength
        self.ink = ink
    }

    /// The Tinted and Vibrant modes: one ink at several strengths, the data in `brand`. `ink` and `brand` turn a strength
    /// into a color. Tinted makes it the ink's opacity, the one thing the system's tint keeps. Vibrant, the Lock Screen's,
    /// makes it an opaque gray: there a pixel's opacity sets how much of the wallpaper's material shows through and its
    /// brightness how vibrant it reads, so Apple asks for opaque grays rather than white at an opacity. No
    /// ground or washes: the system flattens them anyway, and the tips stay true.
    init(ink: @escaping @Sendable (Double) -> Color, brand: @escaping @Sendable (Double) -> Color, surface: Color) {
        let claude = brand(Self.inkStrength[.claude]!), codex = brand(Self.inkStrength[.codex]!), grok = brand(Self.inkStrength[.grok]!)
        self.init(claude: claude, codex: codex, grok: grok, wash: [.claude: claude, .codex: codex, .grok: grok], surface: surface,
                  typical: ink(0.16), empty: ink(0.1), leafRib: nil, now: ink(1),
                  primary: ink(1), secondary: ink(0.72), tertiary: ink(0.48), caption: ink(0.72),
                  marks: Dictionary(uniqueKeysWithValues: PetalTool.allCases.map { ($0, ink(1)) }), monochrome: true, strength: brand,
                  ink: ink)
    }

    func mark(_ tool: PetalTool) -> Color { marks[tool] ?? primary }

    /// Each of the six days before under today's petals: the ink at 5%, Juan's cap, so where all six overlap
    /// on a heavy week they reach about 26% and a quiet week stays faint. An opacity of the one ink in every look,
    /// which a tinted Home Screen keeps, so there the layers still read as density. The Lock Screen draws no bloom: its
    /// grays are opaque, so layers couldn't stack.
    var layer: Color { primary.opacity(Self.layerStrength) }
    static let layerStrength = 0.05

    func color(_ brand: WidgetSnapshot.Brand) -> Color { brand == .claude ? claude : codex }

    func color(_ tool: PetalTool) -> Color {
        switch tool {
        case .claude: claude
        case .codex: codex
        case .grok: grok
        }
    }

    /// An hour's cell: empty with no tokens, else the hour's brand at its level's strength. In the one-ink modes that's the
    /// tool's strength of the ink times the level's, so on the Lock Screen it stays an opaque gray.
    func heat(_ hour: WidgetSnapshot.Hour, level: Int) -> Color { heat(hour.brand, level: level) }

    func heat(_ brand: WidgetSnapshot.Brand, level: Int) -> Color {
        guard level > 0 else { return empty }
        let strength = Self.levelOpacity[min(level, 6)]
        guard let ink = self.strength else { return color(brand).opacity(strength) }
        return ink(Self.inkStrength[PetalTool(brand)]! * strength)
    }

    /// A day before today in the Week widget: the ink at half its heat level's strength, so the days before
    /// stay quieter than today, as the bloom's layers do. An opacity of the ink in color and tinted, and an opaque gray
    /// on the Lock Screen, where the levels still step apart on the material.
    func past(level: Int) -> Color {
        guard level > 0 else { return empty }
        let strength = Self.levelOpacity[min(level, 6)] * Self.pastStrength
        return ink?(strength) ?? primary.opacity(strength)
    }

    static let pastStrength = 0.5
}

extension View {
    /// Stands in for the Lock Screen's vibrant material where no system draws it, in the app and the contact sheet: the
    /// widget's grays brighten a dark wallpaper as the material does, or darken a light one.
    public func vibrantPreview(onLight: Bool) -> some View {
        modifier(VibrantPreview(onLight: onLight))
    }
}

private struct VibrantPreview: ViewModifier {
    let onLight: Bool

    func body(content: Content) -> some View {
        if onLight {
            content.compositingGroup().colorInvert().blendMode(.multiply)
        } else {
            content.compositingGroup().blendMode(.screen)
        }
    }
}

/// The widget's own background: Nocturne's flat ground. In tinted and clear Home Screens the system draws its own.
public struct RhythmBackground: View {
    @Environment(\.colorScheme) private var scheme

    public init() {}

    public var body: some View {
        Rectangle().fill((scheme == .dark ? RhythmLook.dark : RhythmLook.light).ground ?? .clear)
    }
}

extension RhythmLook {
    /// The flat ground, blush or plum, with no gradient: Juan didn't want the still life's on the plate, and the
    /// widgets follow it. Nil where the system draws its own.
    public var ground: Color? {
        switch self {
        case .light, .dark: palette.surface
        case .accented, .vibrant: nil
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
