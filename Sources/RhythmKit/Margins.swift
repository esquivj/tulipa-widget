import SwiftUI

extension EnvironmentValues {
    /// The margins the widget's content keeps from its edges. The widget sets the system's (`widgetContentMargins`); the
    /// app and the contact sheet leave it nil, and each size takes the iPhone's, `homeScreen` or `lockScreen`.
    @Entry public var rhythmMargins: EdgeInsets? = nil
}

extension EdgeInsets {
    /// The system's standard margins on the iPhone Home Screen (Figma's space/widget).
    static var homeScreen: EdgeInsets { EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16) }
    /// The Lock Screen's: its widgets keep none. Apple says only that they're smaller there.
    static var lockScreen: EdgeInsets { EdgeInsets() }

    /// Apple's tighter margins for graphics, 11 points where the standard is 16 (Figma's space/graphic): the small
    /// widget's bloom, which is the whole widget.
    var graphic: EdgeInsets {
        EdgeInsets(top: top * 11 / 16, leading: leading * 11 / 16, bottom: bottom * 11 / 16, trailing: trailing * 11 / 16)
    }
}

extension CGSize {
    /// The room inside `margins`.
    func inset(by margins: EdgeInsets) -> CGSize {
        CGSize(width: max(0, width - margins.leading - margins.trailing), height: max(0, height - margins.top - margins.bottom))
    }
}
