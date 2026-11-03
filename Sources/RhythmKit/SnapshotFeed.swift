import Foundation
import TokenLedger

/// Today's snapshot as the phone sees it: fetched from the mini over the tailnet, cached in this process's own container,
/// and the cache shown (with its time) when the phone is off the tailnet.
public enum SnapshotFeed {
    public static let path = "/tokenwidget/snapshot.json"

    /// Built from Info.plist's TokenWidgetFeedHost, which the git-ignored local config fills in. Nil when the build has none.
    public static var url: URL? {
        guard let host = Bundle.main.object(forInfoDictionaryKey: "TokenWidgetFeedHost") as? String, !host.isEmpty else { return nil }
        return URL(string: "https://\(host)\(path)")
    }

    public static var cacheFile: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "snapshot.json")
    }

    public static func cached(at file: URL = cacheFile) -> WidgetSnapshot? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? LedgerJSON.decoder().decode(WidgetSnapshot.self, from: data)
    }

    /// The feed's snapshot when it answers in time with something that decodes, which then replaces the cache; otherwise the cache.
    public static func latest(from url: URL? = url, cache: URL = cacheFile, timeout: TimeInterval = 8) async -> WidgetSnapshot? {
        if let url {
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
            if let (data, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse).map({ $0.statusCode == 200 }) ?? true,
               let snapshot = try? LedgerJSON.decoder().decode(WidgetSnapshot.self, from: data) {
                try? data.write(to: cache, options: .atomic)
                return snapshot
            }
        }
        return cached(at: cache)
    }
}
