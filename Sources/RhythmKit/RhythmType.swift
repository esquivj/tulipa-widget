import SwiftUI

/// The Figma file's Rhythm text styles, in Tulipa's two families: Geist Serif for the totals and the plate
/// caption, as on the app's plate, and SF Pro Rounded for everything else. Each follows one of iOS's text styles as the
/// person's text size changes (Dynamic Type), up to `cap`. The sizes come from Apple's Dynamic Type table rather
/// than `Font.TextStyle`, because the contact sheet draws on a Mac, where text styles have the Mac's sizes and don't grow.
struct RhythmType: Sendable {
    /// The iOS text styles the widgets follow, with Apple's sizes for each text size from xSmall to AX5.
    enum Ramp: Sendable {
        case title1, title2, body, subheadline, footnote, caption1, caption2

        var sizes: [CGFloat] {
            switch self {
            case .title1: [25, 26, 27, 28, 30, 32, 34, 38, 43, 48, 53, 58]
            case .title2: [19, 20, 21, 22, 24, 26, 28, 34, 39, 44, 50, 56]
            case .body: [14, 15, 16, 17, 19, 21, 23, 28, 33, 40, 47, 53]
            case .subheadline: [12, 13, 14, 15, 17, 19, 21, 25, 30, 36, 42, 49]
            case .footnote: [12, 12, 12, 13, 15, 17, 19, 23, 27, 33, 38, 44]
            case .caption1: [11, 11, 11, 12, 14, 16, 18, 22, 26, 32, 37, 43]
            case .caption2: [11, 11, 11, 11, 13, 15, 17, 20, 24, 29, 34, 40]
            }
        }

        /// How much larger than at the default text size, Large, the style is at `dynamicType`, stopping at `cap`.
        func scale(at dynamicType: DynamicTypeSize) -> CGFloat {
            let index = { (size: DynamicTypeSize) in DynamicTypeSize.allCases.firstIndex(of: size) ?? 3 }
            return sizes[index(min(dynamicType, RhythmType.cap))] / sizes[index(.large)]
        }
    }

    let ramp: Ramp
    /// The Figma file's size, at the default text size.
    let size: CGFloat
    var weight: Font.Weight = .regular
    /// Geist Serif, bundled with the app and the widget, which has one weight. Otherwise SF Pro Rounded.
    var serif = false
    /// The smallest it may shrink to fit its room: Apple's 11-point minimum, or 70% of a total.
    var smallest: CGFloat = 11

    static let totalSmall = RhythmType(ramp: .title2, size: 22, serif: true, smallest: 15.4)
    static let totalLarge = RhythmType(ramp: .title1, size: 30, serif: true, smallest: 21)
    static let unit = RhythmType(ramp: .caption2, size: 11)
    static let share = RhythmType(ramp: .caption2, size: 11)
    /// The plate caption, like the caption under a botanical plate. Geist Serif has no italic, so it stands upright.
    static let caption = RhythmType(ramp: .caption1, size: 12, serif: true)
    /// The numbers' day over the medium widget's lines, "Saturday, 31 October", in the plate's words.
    static let day = RhythmType(ramp: .subheadline, size: 15, serif: true)
    /// The same under the large widget's bloom.
    static let dayLarge = RhythmType(ramp: .body, size: 17, serif: true)
    static let heading = RhythmType(ramp: .caption1, size: 12, weight: .semibold)
    static let axis = RhythmType(ramp: .caption2, size: 11)
    static let lockTitle = RhythmType(ramp: .subheadline, size: 15, weight: .semibold)
    static let lockBody = RhythmType(ramp: .footnote, size: 13)
    static let lockRow = RhythmType(ramp: .caption2, size: 11, weight: .semibold)

    /// The largest text size the widgets grow to. Their sizes are fixed, and past xLarge the bloom's middle and the
    /// tools' lines can't hold the text.
    static let cap = DynamicTypeSize.xLarge

    func scale(at dynamicType: DynamicTypeSize) -> CGFloat { ramp.scale(at: dynamicType) }

    func size(at dynamicType: DynamicTypeSize) -> CGFloat { size * scale(at: dynamicType) }

    /// A fixed size, since `size(at:)` has already followed the text size.
    func font(at dynamicType: DynamicTypeSize) -> Font {
        serif ? .custom(PlateType.serif, fixedSize: size(at: dynamicType)) : .system(size: size(at: dynamicType), weight: weight, design: .rounded)
    }

    /// The scale factor text in this style may shrink by to fit, which gives back what Dynamic Type added but never takes
    /// it below `smallest`. At the default text size 11-point text can't shrink at all.
    func shrink(at dynamicType: DynamicTypeSize) -> CGFloat { min(1, smallest / size(at: dynamicType)) }
}

extension View {
    /// Sets text in a Rhythm style at the person's text size, free to shrink to fit as far as the style allows.
    func rhythmFont(_ type: RhythmType) -> some View {
        modifier(RhythmFont(type: type))
    }
}

private struct RhythmFont: ViewModifier {
    let type: RhythmType
    @Environment(\.dynamicTypeSize) private var dynamicType

    func body(content: Content) -> some View {
        content.font(type.font(at: dynamicType)).minimumScaleFactor(type.shrink(at: dynamicType))
    }
}
