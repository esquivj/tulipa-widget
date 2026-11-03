import Foundation
import RhythmKit
import Testing
import TokenLedger

struct SnapshotFeedTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "feed-tests-\(UUID().uuidString)")

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    @Test func `a feed that answers replaces the cache`() async throws {
        let served = folder.appending(path: "snapshot.json")
        try LedgerJSON.encoder().encode(WidgetSnapshot.sample).write(to: served)
        let cache = folder.appending(path: "cache.json")
        let snapshot = await SnapshotFeed.latest(from: served, cache: cache)
        #expect(snapshot == .sample)
        #expect(SnapshotFeed.cached(at: cache) == .sample)
    }

    @Test func `a feed that fails or serves garbage falls back to the cache`() async throws {
        let cache = folder.appending(path: "cache.json")
        try LedgerJSON.encoder().encode(WidgetSnapshot.sample).write(to: cache)
        #expect(await SnapshotFeed.latest(from: folder.appending(path: "missing.json"), cache: cache) == .sample)
        let garbage = folder.appending(path: "garbage.json")
        try Data("not a snapshot".utf8).write(to: garbage)
        #expect(await SnapshotFeed.latest(from: garbage, cache: cache) == .sample)
        #expect(await SnapshotFeed.latest(from: nil, cache: folder.appending(path: "none.json")) == nil)
    }
}
