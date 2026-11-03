#if os(macOS)
import Foundation
import TokenLedger

/// The hub's own record of plan readings, one JSON line each, kept 35 days. It lets a window's changes be drawn (Grok's
/// hourly petals) and leaves a source's last reading in place when a check fails.
public enum MeterHistory {
    public static func read(_ file: URL) -> [MeterSample] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        let decoder = LedgerJSON.decoder()
        return Lines(data).compactMap { try? decoder.decode(MeterSample.self, from: $0) }
    }

    /// Adds `samples`, drops readings from before `cutoff` and exact repeats (Codex's reading stays the same until its
    /// next turn), and rewrites the file in time order.
    public static func append(_ samples: [MeterSample], to file: URL, keepingSince cutoff: Date) throws {
        let kept = Set(read(file) + samples).filter { $0.time >= cutoff }
            .sorted { ($0.time, $0.vendor.rawValue, $0.window) < ($1.time, $1.vendor.rawValue, $1.window) }
        let encoder = LedgerJSON.encoder()
        var data = Data()
        for sample in kept {
            data.append(try encoder.encode(sample))
            data.append(0x0A)
        }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
    }
}
#endif
