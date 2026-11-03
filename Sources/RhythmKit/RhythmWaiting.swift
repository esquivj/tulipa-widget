import SwiftUI

/// What the widget shows while the phone has no snapshot it can read, such as a fresh install off the tailnet: what it's
/// waiting for, and no numbers. The placeholder and the widget gallery keep the invented week.
public struct RhythmWaiting: View {
    public enum Size: Sendable {
        case small, wide, rectangular
        /// The Lock Screen's circle, for the Week widget.
        case circular
    }

    let size: Size
    let look: RhythmLook
    @Environment(\.rhythmMargins) private var margins

    public init(size: Size, look: RhythmLook) {
        self.size = size
        self.look = look
    }

    nonisolated static let line = "Waiting for the Mac mini"

    public var body: some View {
        let palette = look.palette
        Group {
            switch size {
            case .small:
                Text("Waiting for\nthe Mac mini").rhythmFont(.heading).foregroundStyle(palette.secondary)
            case .wide:
                VStack(spacing: 4) {
                    Text(Self.line).rhythmFont(.heading).foregroundStyle(palette.primary)
                    Text("Your hours show up once your phone reaches it.").rhythmFont(.unit).foregroundStyle(palette.secondary)
                }
                .padding(margins ?? .homeScreen)
            case .rectangular:
                Text(Self.line).rhythmFont(.lockBody).foregroundStyle(palette.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(margins ?? .lockScreen)
            case .circular:
                Text("Waiting for\nthe Mac mini").rhythmFont(.unit).foregroundStyle(palette.secondary)
                    .padding(margins ?? .lockScreen)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.line)
    }
}
