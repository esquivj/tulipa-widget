import Foundation

/// Rhythm's app icon: three petals from one point, Claude's coral in the middle and in front, Codex's blue leaning left
/// and Grok's green leaning right. Original artwork with no company marks. It ships as an Icon Composer file, a solid
/// background and one group per petal, so iOS masks the corners, adds the glass and builds Clear and Tinted itself.
enum AppIcon {
    /// An ellipse `width` by `height` (fractions of the side) grown from the base and turned `angle` radians about it,
    /// clockwise. Its colors in Default and Dark, and its strength in Mono, the gray iOS builds Clear and Tinted from.
    struct Petal {
        let name: String
        let width: Double, height: Double, angle: Double
        let light: UInt32, dark: UInt32, mono: Double
    }

    /// Front first, the order Icon Composer lists groups in. The numbers are the Figma master's (Rhythm App Icon). Default
    /// wears the dark icon too (Juan's ask), so the icon is the same in light and dark.
    static let petals = [
        Petal(name: "Claude", width: 0.24, height: 0.58, angle: 0, light: 0xD97757, dark: 0xD97757, mono: 1),
        Petal(name: "Codex", width: 0.22, height: 0.48, angle: -0.62, light: 0x3A86CC, dark: 0x3A86CC, mono: 0.7),
        Petal(name: "Grok", width: 0.22, height: 0.48, angle: 0.62, light: 0x14B08A, dark: 0x14B08A, mono: 0.45),
    ]
    static let background = (light: UInt32(0x141312), dark: UInt32(0x141312))
    static let side = 1024.0
    /// Where the petals meet. It sits low because they reach up from it, which centers the mark's bounds on the canvas.
    static let base = (x: side * 0.5, y: side * 0.78)

    /// A petal as a full-canvas SVG, so it lands in place in its group.
    static func svg(_ petal: Petal) -> String {
        let width = side * petal.width, height = side * petal.height
        let ellipse = #"<ellipse cx="0" cy="\#(number(-height / 2))" rx="\#(number(width / 2))" ry="\#(number(height / 2))" "#
            + #"transform="translate(\#(number(base.x)) \#(number(base.y))) rotate(\#(number(petal.angle * 180 / .pi)))" fill="\#(hex(petal.light))"/>"#
        return #"<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">\#(ellipse)</svg>"#
    }

    /// The document Icon Composer reads. Each petal's color is set per appearance; the groups keep Icon Composer's glass.
    static var document: [String: Any] {
        [
            "fill-specializations": [
                ["value": ["solid": srgb(background.light)]],
                ["appearance": "dark", "value": ["solid": srgb(background.dark)]],
            ],
            "groups": petals.map { petal in
                ["name": petal.name, "layers": [[
                    "image-name": "\(petal.name).svg",
                    "name": petal.name,
                    "fill-specializations": [
                        ["value": ["solid": srgb(petal.light)]],
                        ["appearance": "dark", "value": ["solid": srgb(petal.dark)]],
                        ["appearance": "tinted", "value": ["solid": String(format: "gray:%.5f,1.00000", petal.mono)]],
                    ],
                ]]]
            },
            "supported-platforms": ["squares": "shared"],
        ]
    }

    private static func number(_ value: Double) -> String { String(format: "%.3f", value) }
    private static func hex(_ rgb: UInt32) -> String { String(format: "#%06X", rgb) }
    private static func srgb(_ rgb: UInt32) -> String {
        String(format: "srgb:%.5f,%.5f,%.5f,1.00000", Double(rgb >> 16 & 0xFF) / 255, Double(rgb >> 8 & 0xFF) / 255, Double(rgb & 0xFF) / 255)
    }
}

/// Writes the icon as an Icon Composer file: `icon.json` and one SVG per petal, replacing whatever was there.
func writeAppIcon(to bundle: URL) throws {
    let assets = bundle.appending(path: "Assets")
    try? FileManager.default.removeItem(at: bundle)
    try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
    for petal in AppIcon.petals {
        try Data(AppIcon.svg(petal).utf8).write(to: assets.appending(path: "\(petal.name).svg"))
    }
    try JSONSerialization.data(withJSONObject: AppIcon.document, options: [.prettyPrinted, .sortedKeys])
        .write(to: bundle.appending(path: "icon.json"))
    print("wrote \(bundle.lastPathComponent): \(AppIcon.petals.map(\.name).joined(separator: ", "))")
}
