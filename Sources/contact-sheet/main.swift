import CoreText
import Foundation
import ImageIO
import RhythmKit
import SwiftUI
import TokenLedger
import UniformTypeIdentifiers

/// Renders every fixture in every family and look into one PNG, with no simulator.
/// Usage: contact-sheet [FIXTURE_DIR] [OUT.png]
///        contact-sheet app-icon [ICON_FILE]   (the app icon as an Icon Composer file)
///        contact-sheet plate [FIXTURE] [OUT.png]   (the app's plate and its Widgets sheet)
let arguments = CommandLine.arguments
// The app and the widget bundle Geist Serif. Register the same file here, so a Mac without it installed never
// draws the totals and captions in SF Pro instead.
CTFontManagerRegisterFontsForURL(URL(filePath: "Apps/Fonts/GeistSerif-Regular.ttf") as CFURL, .process, nil)
if arguments.count > 1, arguments[1] == "app-icon" {
    try writeAppIcon(to: URL(filePath: arguments.count > 2 ? arguments[2] : "Apps/iOS/AppIcon.icon"))
    exit(0)
}
if arguments.count > 1, arguments[1] == "plate" {
    try renderPlate(fixture: URL(filePath: arguments.count > 2 ? arguments[2] : "data/fixtures/2-typical.json"),
                    to: URL(filePath: arguments.count > 3 ? arguments[3] : "shots/plate.png"))
    exit(0)
}
let folder = URL(filePath: arguments.count > 1 ? arguments[1] : "data/fixtures")
let output = URL(filePath: arguments.count > 2 ? arguments[2] : "shots/contact-sheet.png")

// OUT.png holds the light look and the Lock Screen at the Figma file's sizes. Beside it, OUT-dark.png, OUT-tinted.png
// and OUT-clear.png hold the other looks, OUT-sizes.png today's fixture and a quiet afternoon at two smaller iPhones'
// sizes, and OUT-text.png the same at the largest text size the widgets grow to and at the largest there is.
// OUT-week.png and its own -dark, -tinted, -clear, -sizes and -text siblings do the same for the Week widget.

let decoder = LedgerJSON.decoder()
let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter { $0.pathExtension == "json" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
let fixtures = try files.map { ($0.deletingPathExtension().lastPathComponent, try decoder.decode(WidgetSnapshot.self, from: Data(contentsOf: $0))) }
guard !fixtures.isEmpty else {
    FileHandle.standardError.write(Data("no fixtures in \(folder.path); run `ledger fixtures` first\n".utf8))
    exit(1)
}

struct Backdrop {
    let label: String
    let look: RhythmLook
    let wallpaper: AnyShapeStyle
    let card: AnyShapeStyle?
    /// On the Lock Screen, whether the wallpaper is light, for `vibrantPreview(onLight:)`.
    var lockOnLight: Bool?
}

/// A widget's sizes on one phone: small, medium, large and the Lock Screen's rectangle.
struct Phone {
    let label: String
    let small: CGFloat
    let wide: CGFloat
    let large: CGFloat
    let lock: CGSize
}

/// The Figma file's frames, which are the 6.7-inch iPhones', then two smaller phones'.
let figmaSizes = Phone(label: "430-point iPhone", small: 170, wide: 364, large: 382, lock: CGSize(width: 172, height: 76))
let smallerPhones = [
    Phone(label: "393-point iPhone", small: 158, wide: 338, large: 354, lock: CGSize(width: 160, height: 72)),
    Phone(label: "375-point iPhone", small: 155, wide: 329, large: 345, lock: CGSize(width: 157, height: 72)),
]

/// The Figma file's wallpapers.
let photo = AnyShapeStyle(LinearGradient(colors: [Color(red: 0.231, green: 0.31, blue: 0.502), Color(red: 0.431, green: 0.2, blue: 0.322)], startPoint: .topLeading, endPoint: .bottomTrailing))
let lightWall = AnyShapeStyle(Color(red: 0.894, green: 0.882, blue: 0.855))
let looks: [Backdrop] = [
    Backdrop(label: "Light", look: .light, wallpaper: lightWall, card: RhythmLook.light.ground.map(AnyShapeStyle.init)),
    Backdrop(label: "Dark", look: .dark, wallpaper: AnyShapeStyle(Color(red: 0.055, green: 0.055, blue: 0.063)), card: RhythmLook.dark.ground.map(AnyShapeStyle.init)),
    Backdrop(label: "Tinted", look: .accented(tint: Color(red: 1, green: 0.71, blue: 0.41)), wallpaper: photo, card: AnyShapeStyle(Color.black.opacity(0.32))),
    Backdrop(label: "Clear", look: .accented(tint: nil), wallpaper: photo, card: AnyShapeStyle(Color.white.opacity(0.13))),
]
let lockBackdrops: [Backdrop] = [
    Backdrop(label: "Lock, light", look: .vibrant, wallpaper: lightWall, card: nil, lockOnLight: true),
    Backdrop(label: "Lock, dark", look: .vibrant, wallpaper: photo, card: nil, lockOnLight: false),
]

/// One widget on its wallpaper. On the Lock Screen the widget's grays pass through a stand-in for the system's material.
struct Cell<Content: View>: View {
    let backdrop: Backdrop
    let size: CGSize
    @ViewBuilder let content: Content

    var body: some View {
        Group {
            if let onLight = backdrop.lockOnLight { content.vibrantPreview(onLight: onLight) } else { content }
        }
        .frame(width: size.width, height: size.height)
        .background {
            if let card = backdrop.card { RoundedRectangle(cornerRadius: 24, style: .continuous).fill(card) }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18).fill(backdrop.wallpaper))
    }
}

/// A fixture, a reinstall date when the row is about the reminder, and the moment it's shown at when the row is about
/// numbers that aren't current. No snapshot is the widget waiting for one.
struct Row {
    let name: String
    let snapshot: WidgetSnapshot?
    var installExpires: Date?
    var now: Date?
}

/// The day as the mini published it at 2:10 PM: the hours after are still blank.
func publishedAtTwoTen(_ snapshot: WidgetSnapshot) -> WidgetSnapshot {
    var early = snapshot
    let clock = LocalClock(TimeZone(identifier: snapshot.timeZone) ?? .current)
    early.asOf = clock.time(on: snapshot.date, hour: 14, minute: 10)
    if let last = early.days.indices.last { early.days[last].hours = early.days[last].hours.enumerated().map { $0.offset > 14 ? .quiet : $0.element } }
    return early
}

/// A day whose first weekly reading resets at 5:59 PM, as on the last day of a week: Usage Left gives the time.
func resettingTonight(_ snapshot: WidgetSnapshot) -> WidgetSnapshot {
    var tonight = snapshot
    let clock = LocalClock(TimeZone(identifier: snapshot.timeZone) ?? .current)
    if let first = tonight.limits.firstIndex(where: { $0.window == "weekly" }) {
        tonight.limits[first].resetsAt = clock.time(on: snapshot.date, hour: 17, minute: 59)
    }
    return tonight
}

/// The typical day again: in the free profile's last two days, published at 2:10 PM and seen at 5, and seen the next
/// morning. A day with weekly readings again, with one resetting tonight. The quietest day with any tokens, published
/// at 2:10 PM and seen then: a few petals on an afternoon still under way, over the week's layers. Then the widget with
/// no snapshot. So every status shows somewhere.
let typical = fixtures.filter { $0.0.hasSuffix("typical") }
let limited = fixtures.filter { !$0.1.limits.isEmpty }.prefix(1)
let quietest = fixtures.filter { $0.1.today.total > 0 }.min { $0.1.today.total < $1.1.today.total }
let rows = fixtures.map { Row(name: $0.0, snapshot: $0.1) }
    + typical.map { Row(name: "\($0.0), reinstall due", snapshot: $0.1, installExpires: $0.1.asOf.addingTimeInterval(30 * 3600)) }
    + typical.map { name, day in
        Row(name: "\(name), seen at 5 PM", snapshot: publishedAtTwoTen(day), now: LocalClock(TimeZone(identifier: day.timeZone) ?? .current).time(on: day.date, hour: 17))
    }
    + typical.map { name, day in
        let clock = LocalClock(TimeZone(identifier: day.timeZone) ?? .current)
        return Row(name: "\(name), seen the next morning", snapshot: day, now: clock.time(on: day.date, hour: 12).addingTimeInterval(21 * 3600))
    }
    + limited.map { Row(name: "\($0.0), a week resetting tonight", snapshot: resettingTonight($0.1)) }
    + (quietest.map { [Row(name: "\($0.0), published at 2:10 PM", snapshot: publishedAtTwoTen($0.1))] } ?? [])
    + [Row(name: "waiting for the mini", snapshot: nil)]

/// The widget a sheet draws: Tulipa, or the Week widget with its Lock Screen circle.
enum Kind {
    case tulipa, week
}

struct Sheet: View {
    let title: String
    let backdrop: Backdrop
    let phone: Phone
    let rows: [Row]
    let showLock: Bool
    var kind = Kind.tulipa

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.system(size: 18, weight: .semibold))
            Text("Rows are fixture days from the ledgers. Small, medium and large at the \(phone.label)'s sizes\(showLock ? "; the Lock Screen is always one color" : "").")
                .font(.system(size: 12)).foregroundStyle(.secondary)
            ForEach(rows, id: \.name) { row in
                VStack(alignment: .leading, spacing: 6) {
                    Text(row.snapshot.map { "\(row.name) · \($0.date) · \(TokenCount.short($0.today.total)) tokens, \($0.today.share)" } ?? row.name)
                        .font(.system(size: 12, weight: .semibold))
                    HStack(alignment: .top, spacing: 12) {
                        Cell(backdrop: backdrop, size: CGSize(width: phone.small, height: phone.small)) {
                            if let snapshot = row.snapshot {
                                switch kind {
                                case .tulipa: RhythmSmall(snapshot: snapshot, look: backdrop.look, installExpires: row.installExpires, now: row.now)
                                case .week: RhythmWeekSmall(snapshot: snapshot, look: backdrop.look, installExpires: row.installExpires, now: row.now)
                                }
                            } else {
                                RhythmWaiting(size: .small, look: backdrop.look)
                            }
                        }
                        Cell(backdrop: backdrop, size: CGSize(width: phone.wide, height: phone.small)) {
                            if let snapshot = row.snapshot {
                                switch kind {
                                case .tulipa: RhythmMedium(snapshot: snapshot, look: backdrop.look, installExpires: row.installExpires, now: row.now)
                                case .week: RhythmWeekMedium(snapshot: snapshot, look: backdrop.look, installExpires: row.installExpires, now: row.now)
                                }
                            } else {
                                RhythmWaiting(size: .wide, look: backdrop.look)
                            }
                        }
                        Cell(backdrop: backdrop, size: CGSize(width: phone.wide, height: phone.large)) {
                            if let snapshot = row.snapshot {
                                switch kind {
                                case .tulipa: RhythmLarge(snapshot: snapshot, look: backdrop.look, installExpires: row.installExpires, now: row.now)
                                case .week: RhythmWeekLarge(snapshot: snapshot, look: backdrop.look, installExpires: row.installExpires, now: row.now)
                                }
                            } else {
                                RhythmWaiting(size: .wide, look: backdrop.look)
                            }
                        }
                        if showLock {
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(lockBackdrops, id: \.label) { lock in
                                    Cell(backdrop: lock, size: phone.lock) {
                                        if let snapshot = row.snapshot {
                                            switch kind {
                                            case .tulipa: RhythmRectangular(snapshot: snapshot, look: lock.look, installExpires: row.installExpires, now: row.now)
                                            case .week: RhythmWeekRectangular(snapshot: snapshot, look: lock.look, installExpires: row.installExpires, now: row.now)
                                            }
                                        } else {
                                            RhythmWaiting(size: .rectangular, look: lock.look)
                                        }
                                    }
                                }
                                // Tulipa's second Lock Screen widget, Usage Left, or the Week widget's circle.
                                ForEach(lockBackdrops, id: \.label) { lock in
                                    switch kind {
                                    case .tulipa:
                                        Cell(backdrop: lock, size: phone.lock) {
                                            if let snapshot = row.snapshot {
                                                RhythmUsageLeft(snapshot: snapshot, look: lock.look, now: row.now)
                                            } else {
                                                RhythmWaiting(size: .rectangular, look: lock.look)
                                            }
                                        }
                                    case .week:
                                        Cell(backdrop: lock, size: CGSize(width: phone.lock.height, height: phone.lock.height)) {
                                            if let snapshot = row.snapshot {
                                                RhythmWeekCircular(snapshot: snapshot, look: lock.look, installExpires: row.installExpires, now: row.now)
                                            } else {
                                                RhythmWaiting(size: .circular, look: lock.look)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding(24)
        .background(Color(red: 0.96, green: 0.955, blue: 0.94))
        .environment(\.colorScheme, .light)
        .environment(\.locale, Locale(identifier: "en_US"))
    }
}

@MainActor
func render(_ view: some View, to file: URL) throws {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    guard let image = renderer.cgImage else {
        FileHandle.standardError.write(Data("rendering \(file.lastPathComponent) failed\n".utf8))
        exit(1)
    }
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let destination = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else { exit(1) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { exit(1) }
    print("rendered \(file.lastPathComponent), \(image.width)x\(image.height) px")
}

let stem = output.deletingPathExtension().lastPathComponent
// Today, whose layers are the week before it, and the quiet afternoon.
let today = rows.filter { $0.name.hasPrefix("0-today") }
let focus = (today.isEmpty ? Array(rows.prefix(1)) : today) + rows.filter { $0.name.hasSuffix("published at 2:10 PM") }
for (kind, name, prefix) in [(Kind.tulipa, "Tulipa", ""), (.week, "Week", "week-")] {
    let file = { (suffix: String) in output.deletingLastPathComponent().appending(path: "\(stem)-\(prefix)\(suffix).png") }
    for backdrop in looks {
        let light = backdrop.label == "Light"
        let first = kind == .tulipa ? output : output.deletingLastPathComponent().appending(path: "\(stem)-week.png")
        try render(Sheet(title: "\(name), \(backdrop.label.lowercased()), from the ledger", backdrop: backdrop, phone: figmaSizes, rows: rows, showLock: light, kind: kind),
                   to: light ? first : file(backdrop.label.lowercased()))
    }
    try render(HStack(alignment: .top, spacing: 0) {
        ForEach(smallerPhones, id: \.label) { phone in
            Sheet(title: "\(name) on a \(phone.label)", backdrop: looks[0], phone: phone, rows: focus, showLock: true, kind: kind)
        }
    }, to: file("sizes"))
    // The widgets grow with the text size up to xLarge (RhythmType.cap); at AX5 they should look the same as at xLarge.
    try render(HStack(alignment: .top, spacing: 0) {
        ForEach([("xLarge", DynamicTypeSize.xLarge), ("AX5", .accessibility5)], id: \.0) { label, size in
            Sheet(title: "\(name) at the \(label) text size", backdrop: looks[0], phone: figmaSizes, rows: focus, showLock: true, kind: kind)
                .environment(\.dynamicTypeSize, size)
        }
    }, to: file("text"))
}
print("rendered \(fixtures.count) fixtures from \(folder.path)")
