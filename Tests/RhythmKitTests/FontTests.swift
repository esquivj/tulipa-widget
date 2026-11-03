import CoreText
import Foundation
import Testing
@testable import RhythmKit

struct FontTests {
    /// The app and the widget bundle `Apps/Fonts/GeistSerif-Regular.ttf`. If its name and `PlateType`'s drift
    /// apart, SwiftUI quietly draws SF Pro instead, so the name is checked against the file itself.
    @Test func `the bundled Geist Serif is the font the plate asks for`() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../Apps/Fonts/GeistSerif-Regular.ttf").standardized
        let descriptors = try #require(CTFontManagerCreateFontDescriptorsFromURL(file as CFURL) as? [CTFontDescriptor])
        let names = descriptors.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontNameAttribute) as? String }
        #expect(names == [PlateType.serif])
        #expect(FileManager.default.fileExists(atPath: file.deletingLastPathComponent().appending(path: "OFL.txt").path))
    }
}
