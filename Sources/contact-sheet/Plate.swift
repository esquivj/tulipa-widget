import RhythmKit
import SwiftUI
import TokenLedger

/// The app's plate on a 440 pt iPhone: light, dark, light with saved numbers, and waiting, from one fixture as
/// it reads when it's published. Beside OUT.png, OUT-sheet.png holds the Widgets sheet's pages.
@MainActor
func renderPlate(fixture: URL, to output: URL) throws {
    let snapshot = try LedgerJSON.decoder().decode(WidgetSnapshot.self, from: Data(contentsOf: fixture))
    let now = snapshot.asOf
    try render(VStack(alignment: .leading, spacing: 24) {
        Text("Tulipa’s plate, from \(fixture.deletingPathExtension().lastPathComponent)").font(.system(size: 22, weight: .semibold))
        HStack(alignment: .top, spacing: 40) {
            PlatePhone(title: "Light", look: .light) { RhythmPlate(snapshot: snapshot, look: .light, now: now) }
            PlatePhone(title: "Dark", look: .dark) { RhythmPlate(snapshot: snapshot, look: .dark, now: now) }
            PlatePhone(title: "Saved numbers", look: .light) { RhythmPlate(snapshot: snapshot, look: .light, now: now, saved: true) }
            PlatePhone(title: "Waiting", look: .dark) { RhythmPlateWaiting(look: .dark, now: now) }
        }
    }
    .padding(40)
    .background(Color(red: 0.96, green: 0.955, blue: 0.94))
    .environment(\.locale, Locale(identifier: "en_US")), to: output)

    let sheet = output.deletingLastPathComponent().appending(path: "\(output.deletingPathExtension().lastPathComponent)-sheet.png")
    try render(HStack(alignment: .top, spacing: 24) {
        ForEach([PlateLook.light, .dark], id: \.self) { look in
            HStack(alignment: .top, spacing: 0) {
                ForEach(RhythmWidgetPage.Kind.allCases, id: \.self) { kind in
                    RhythmWidgetPage(kind: kind, snapshot: snapshot, look: look, now: now).frame(width: 392).padding(24)
                }
            }
            .background(look.sheet)
            .environment(\.colorScheme, look == .dark ? .dark : .light)
        }
    }
    .padding(40)
    .background(Color(red: 0.96, green: 0.955, blue: 0.94))
    .environment(\.locale, Locale(identifier: "en_US")), to: sheet)
}

/// A 440 by 956 pt phone: the status bar's 62 pt above the plate, its Widgets link at the foot, then the home indicator.
struct PlatePhone<Content: View>: View {
    let title: String
    let look: PlateLook
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.system(size: 15, weight: .semibold))
            VStack(spacing: 0) {
                content
                Spacer(minLength: 0)
                PlateWidgetsLink(look: look) {}
                    .padding(.bottom, 8)
            }
            .padding(.top, 66)
            .padding(.bottom, 34)
            .frame(width: 440, height: 956, alignment: .top)
            .background(look.ground)
            .clipShape(RoundedRectangle(cornerRadius: 56, style: .continuous))
            .environment(\.colorScheme, look == .dark ? .dark : .light)
        }
    }
}
