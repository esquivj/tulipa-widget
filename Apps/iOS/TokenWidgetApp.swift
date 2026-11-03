import RhythmKit
import SwiftUI
import TokenLedger
import WidgetKit

@main
struct TokenWidgetApp: App {
    var body: some Scene {
        WindowGroup { PlateScreen() }
    }
}

/// The app's one screen: today's plate, from the mini's newest snapshot as the widget would judge it now, or
/// waiting for one. Opening it or pulling it down fetches the snapshot and asks the widgets to refresh, since the two keep
/// separate caches. The widget previews live in a sheet behind "Widgets".
struct PlateScreen: View {
    @Environment(\.colorScheme) private var scheme
    @State private var snapshot = SnapshotFeed.cached()
    @State private var saved = false
    @State private var showingWidgets = false

    var body: some View {
        let look: PlateLook = scheme == .dark ? .dark : .light
        ScrollView {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                if let snapshot {
                    RhythmPlate(snapshot: snapshot, look: look, now: context.date, saved: saved)
                } else {
                    RhythmPlateWaiting(look: look, now: context.date)
                }
            }
            .padding(.top, 4)
        }
        .scrollBounceBehavior(.always)
        .refreshable { await refresh() }
        .safeAreaInset(edge: .bottom) {
            PlateWidgetsLink(look: look) { showingWidgets = true }
        }
        .background(look.ground.ignoresSafeArea())
        .sheet(isPresented: $showingWidgets) {
            WidgetsSheet(snapshot: snapshot, look: look)
                .presentationDetents([.medium, .large])
                .presentationBackground(look.sheet)
        }
        .task { await refresh() }
    }

    /// `SnapshotFeed.latest()` rewrites the cache only when the mini answers, so a cache that didn't change means these
    /// are the saved numbers.
    private func refresh() async {
        let before = cacheDate()
        if let fresh = await SnapshotFeed.latest() { snapshot = fresh }
        saved = snapshot != nil && cacheDate() == before
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func cacheDate() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: SnapshotFeed.cacheFile.path))?[.modificationDate] as? Date
    }
}

/// The widgets one at a time, as they look now, each with where it goes and how to add it.
struct WidgetsSheet: View {
    let snapshot: WidgetSnapshot?
    let look: PlateLook
    @Environment(\.dismiss) private var dismiss
    @State private var page = RhythmWidgetPage.Kind.medium

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Widgets").font(PlateType.sheetTitle).foregroundStyle(look.ink)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(look.secondary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(look.ink.opacity(0.07)))
                }
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)
            TabView(selection: $page) {
                ForEach(RhythmWidgetPage.Kind.allCases, id: \.self) { kind in
                    RhythmWidgetPage(kind: kind, snapshot: snapshot, look: look, now: .now)
                        .padding(.horizontal, 24)
                        .tag(kind)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 8) {
                ForEach(RhythmWidgetPage.Kind.allCases, id: \.self) { kind in
                    Circle().fill(look.ink).opacity(kind == page ? 1 : 0.22).frame(width: 6, height: 6)
                }
            }
            .padding(.bottom, 16)
            .accessibilityHidden(true)
        }
    }
}
