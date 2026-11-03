import LedgerCollector
import SwiftUI
import TokenLedger

/// A menu bar app that collects this Mac's ledger and cuts today's snapshot. Publishing to the phone comes with CloudKit.
@main
struct LedgerMacApp: App {
    @State private var status = "Not collected yet"

    var body: some Scene {
        MenuBarExtra("Token Ledger", systemImage: "clock.arrow.circlepath") {
            Text(status)
            Button("Collect now") {
                status = "Collecting…"
                Task { status = await Collection.run() }
            }
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
    }
}

enum Collection {
    /// "mini" or "macbook", from the computer's name, so both Macs' files sort and merge predictably.
    static var machine: String {
        let name = (Host.current().localizedName ?? "mac").lowercased()
        if name.contains("mini") { return "mini" }
        if name.contains("macbook") { return "macbook" }
        return String(name.unicodeScalars.filter(CharacterSet.alphanumerics.contains))
    }

    static func run() async -> String {
        let machine = machine
        do {
            let snapshot = try await publish(machine: machine)
            return "\(TokenCount.short(snapshot.today.total)) tokens today, \(Date.now.formatted(date: .omitted, time: .shortened))"
        } catch {
            return "Collect failed: \(error.localizedDescription)"
        }
    }

    /// Reading every log takes about 20 seconds, so it runs off the main thread.
    @concurrent
    static func publish(machine: String) async throws -> WidgetSnapshot {
        let folder = Publisher.defaultFolder
        let publisher = Publisher(
            collector: Collector(machine: machine),
            ledgers: folder.appending(path: "ledgers"),
            publish: folder.appending(path: "public"),
            expectedMachines: [machine],
            timeZone: .current
        )
        _ = await publisher.readLimits()
        return try publisher.run()
    }
}
