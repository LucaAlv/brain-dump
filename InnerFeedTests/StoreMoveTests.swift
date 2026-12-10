import Foundation
import SwiftData
import Testing

/// Runs the move between two temporary directories that stand in for the app's own container (`old`)
/// and the App Group container (`group`). No test touches a real container.
@Suite("Store move")
final class StoreMoveTests {
    nonisolated let root: URL
    let now = Date(timeIntervalSince1970: 1_795_000_000)

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "StoreMoveTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    /// The app container's `Library/Application Support`, where M1 kept the store.
    var old: URL { root.appending(path: "old") }
    /// The App Group container's `Library/Application Support`.
    var group: URL { root.appending(path: "group/Library/Application Support") }
    var newDirectory: URL { group.appending(path: "InnerFeed") }
    var moveRecord: URL { newDirectory.appending(path: "moved-from-app-container") }

    var move: StoreMove {
        StoreMove(oldStore: old.appending(path: "InnerFeed.store"), newDirectory: newDirectory)
    }

    func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    var staging: URL { group.appending(path: "InnerFeed.partial") }

    /// The files M1's store is made of. Every one of them has to arrive in the group.
    static let storeItems = ["InnerFeed.store", "InnerFeed.store-wal", "InnerFeed.store-shm", ".InnerFeed_SUPPORT"]

    func contents(of directory: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted()
    }

    /// Runs the move with the app's real open, as a launch does, and returns every post in the opened store.
    func launch() throws -> [PostSnapshot] {
        try PostSnapshot.all(in: move.run { try InnerFeedStore.container(at: $0) })
    }

    /// Builds a real store with the model operations, then copies its files to `old` while it is still open:
    /// the state a killed app leaves behind. Returns what the store holds.
    @discardableResult
    func seedOldStore() throws -> [PostSnapshot] {
        let scratch = root.appending(path: "seed-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let container = try InnerFeedStore.container(at: scratch.appending(path: "InnerFeed.store"))
        let context = ModelContext(container)

        let photos = try [TestImages.noisyPhoto(width: 640, height: 480), TestImages.noisyPhoto(width: 480, height: 640)]
        let office = try #require(try Post.create(text: "Office days are better", photos: photos, now: now, in: context))
        try office.edit(text: "Office days make me happier", now: now + 60, in: context)
        try office.edit(text: "Office days make me calmer", now: now + 120, in: context)
        try office.setKind(.idea, now: now + 180, in: context)
        try office.setKind(.learning, now: now + 240, in: context)
        try office.setStarred(true, now: now + 300, in: context)

        let quote = try #require(try Post.create(text: "Done is better than perfect", kind: .quote, now: now + 1000, in: context))
        try quote.setStarred(true, now: now + 1060, in: context)
        try quote.setStarred(false, now: now + 1120, in: context)

        try Post.create(text: "", photos: [TestImages.noisyPhoto(width: 600, height: 600)], now: now + 2000, in: context)

        let deleted = try #require(try Post.create(text: "Not sure about this", now: now + 3000, in: context))
        try deleted.requestDeletion(now: now + 3060, by: "M1", in: context)

        for item in Self.storeItems {
            try FileManager.default.copyItem(at: scratch.appending(path: item), to: old.appending(path: item))
        }
        let seeded = try PostSnapshot.all(in: container)

        // The seed holds what the move has to carry: photos outside the database and recent writes in the WAL.
        #expect(seeded.count == 4)
        #expect(try contents(of: old.appending(path: ".InnerFeed_SUPPORT/_EXTERNAL_DATA")).count == 3)
        let walSize = try FileManager.default.attributesOfItem(atPath: old.appending(path: "InnerFeed.store-wal").path)[.size] as? Int
        #expect((walSize ?? 0) > 0)
        return seeded
    }

    // MARK: move

    @Test func movesEveryPostWithItsPhotosAndHistory() throws {
        let seeded = try seedOldStore()

        #expect(try launch() == seeded)
        #expect(try contents(of: old).isEmpty)
        #expect(exists(moveRecord))
        #expect(!exists(staging))
        let record = try Data(contentsOf: moveRecord)

        // The ordinary launch after the move.
        #expect(try launch() == seeded)
        #expect(try Data(contentsOf: moveRecord) == record)
        #expect(try contents(of: old).isEmpty)
    }

    // MARK: interrupted moves

    @Test func aMoveInterruptedWhileStagingStartsOver() throws {
        let seeded = try seedOldStore()
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: old.appending(path: "InnerFeed.store"), to: staging.appending(path: "InnerFeed.store"))

        #expect(try launch() == seeded)
        #expect(!exists(staging))
        #expect(try contents(of: old).isEmpty)
    }

    @Test func aMoveInterruptedAfterTheCommitRemovesTheOldStoreNextTime() throws {
        let seeded = try seedOldStore()
        try move.stage()
        try move.commit()
        #expect(try contents(of: old) == Self.storeItems.sorted())

        #expect(try launch() == seeded)
        #expect(try contents(of: old).isEmpty)
    }

    @Test func aMoveInterruptedWhileRemovingTheOldStoreFinishesNextTime() throws {
        let seeded = try seedOldStore()
        try move.stage()
        try move.commit()
        for item in ["InnerFeed.store-wal", "InnerFeed.store-shm"] {
            try FileManager.default.removeItem(at: old.appending(path: item))
        }

        #expect(try launch() == seeded)
        #expect(try contents(of: old).isEmpty)
    }

    // MARK: the old store is removed only once the new one is known to be good

    /// A copy of `old` to compare against later.
    func copyOfOld() throws -> URL {
        let copy = root.appending(path: "old-copy")
        try FileManager.default.copyItem(at: old, to: copy)
        return copy
    }

    func oldIsUnchanged(since copy: URL) -> Bool {
        FileManager.default.contentsEqual(atPath: old.path, andPath: copy.path)
    }

    @Test func aCopyThatDiffersIsNotCommittedAndKeepsTheOldStore() throws {
        let seeded = try seedOldStore()
        let original = try copyOfOld()
        try move.stage()
        let photos = staging.appending(path: ".InnerFeed_SUPPORT/_EXTERNAL_DATA")
        let photo = photos.appending(path: try #require(try contents(of: photos).first))
        var bytes = try Data(contentsOf: photo)
        bytes[bytes.startIndex + 100] ^= 0xFF
        try bytes.write(to: photo)

        #expect(throws: StoreMove.Failure.copyDiffers(item: ".InnerFeed_SUPPORT")) { try self.move.commit() }
        #expect(!exists(newDirectory))
        #expect(oldIsUnchanged(since: original))

        #expect(try launch() == seeded)
        #expect(try contents(of: old).isEmpty)
    }

    @Test func aMovedStoreThatWontOpenIsRolledBackAndTheOldStoreOpened() throws {
        struct OpenFailed: Error {}
        let seeded = try seedOldStore()
        let newStore = move.newStore

        let opened = try move.run { url in
            if url == newStore { throw OpenFailed() }
            return try PostSnapshot.all(in: InnerFeedStore.container(at: url))
        }
        #expect(opened == seeded)
        #expect(!exists(newDirectory))
        #expect(!exists(staging))
        #expect(exists(old.appending(path: "InnerFeed.store")))

        // The next launch tries the move again.
        #expect(try launch() == seeded)
        #expect(exists(moveRecord))
        #expect(try contents(of: old).isEmpty)
    }

    /// A CloudKit setup that fails looks like a store that won't open. The app's open falls back to a local
    /// store, so the move commits instead of rolling back on every launch.
    @Test func aMovedStoreWhoseSyncFailsStillCommitsTheMove() throws {
        struct SyncUnavailable: Error {}
        let seeded = try seedOldStore()

        let opened = try move.run { url in
            try PostSnapshot.all(in: InnerFeedStore.open(at: url, sync: .cloudKit) { url, sync in
                if sync == .cloudKit { throw SyncUnavailable() }
                return try InnerFeedStore.container(at: url)
            })
        }
        #expect(opened == seeded)
        #expect(exists(moveRecord))
        #expect(try contents(of: old).isEmpty)
    }

    @Test func aMoveThatCantOpenEitherStoreThrowsAndKeepsTheOldStore() throws {
        struct OpenFailed: Error {}
        let seeded = try seedOldStore()
        let original = try copyOfOld()

        #expect(throws: OpenFailed.self) { try self.move.run { (_: URL) -> Int in throw OpenFailed() } }
        #expect(!exists(newDirectory))
        #expect(oldIsUnchanged(since: original))

        #expect(try launch() == seeded)
        #expect(try contents(of: old).isEmpty)
    }

    @Test func aFailedRemovalOfTheOldStoreStillOpensTheMovedStore() throws {
        let seeded = try seedOldStore()
        func setOldWritable(_ writable: Bool) throws {
            try FileManager.default.setAttributes([.posixPermissions: writable ? 0o755 : 0o555], ofItemAtPath: old.path)
        }
        try setOldWritable(false)
        defer { try? setOldWritable(true) }

        #expect(try launch() == seeded)
        #expect(exists(old.appending(path: "InnerFeed.store")))

        try setOldWritable(true)
        #expect(try launch() == seeded)
        #expect(try contents(of: old).isEmpty)
    }

    // MARK: stores the move didn't make

    @Test func aStoreCreatedAtTheOldLocationAfterTheMoveIsKept() throws {
        let seeded = try seedOldStore()
        #expect(try launch() == seeded)

        // A build without the move, such as another branch installed on its own, starts a store at the old location.
        let laterStore = old.appending(path: "InnerFeed.store")
        do {
            let container = try InnerFeedStore.container(at: laterStore)
            try Post.create(text: "Written by an older build", now: now + 5000, in: ModelContext(container))
        }

        #expect(try launch() == seeded)
        #expect(try PostSnapshot.all(in: InnerFeedStore.container(at: laterStore)).map(\.text) == ["Written by an older build"])
    }

    /// Writes a post into the store at the old location, as a build without the move would.
    func writeToOldStore(_ text: String) throws {
        let container = try InnerFeedStore.container(at: old.appending(path: "InnerFeed.store"))
        try Post.create(text: text, now: now + 5000, in: ModelContext(container))
    }

    func oldStoreTexts() throws -> [String] {
        try PostSnapshot.all(in: InnerFeedStore.container(at: old.appending(path: "InnerFeed.store"))).map(\.text)
    }

    @Test func theMovedOldStoreIsKeptIfWrittenToAfterTheMove() throws {
        let seeded = try seedOldStore()
        // The move committed, but the moved store didn't open, so the old store stayed.
        try move.stage()
        try move.commit()
        // Another build, installed before the next launch of this one, kept writing to the old store.
        try writeToOldStore("Written by an older build")

        #expect(try launch() == seeded)
        #expect(try oldStoreTexts().contains("Written by an older build"))
    }

    @Test func aPartlyRemovedOldStoreIsKeptIfWrittenToAfterTheMove() throws {
        let seeded = try seedOldStore()
        try move.stage()
        try move.commit()
        // The removal stopped after the -wal and -shm, then another build wrote to what was left.
        for item in ["InnerFeed.store-wal", "InnerFeed.store-shm"] {
            try FileManager.default.removeItem(at: old.appending(path: item))
        }
        try writeToOldStore("Written by an older build")

        #expect(try launch() == seeded)
        #expect(try oldStoreTexts().contains("Written by an older build"))
    }

    @Test func aGroupStoreTheMoveDidntCreateIsOpenedAndTheOldStoreKept() throws {
        // Something else, such as an extension, created the group store before the app moved the old one.
        try FileManager.default.createDirectory(at: newDirectory, withIntermediateDirectories: true)
        do {
            let container = try InnerFeedStore.container(at: newDirectory.appending(path: "InnerFeed.store"))
            try Post.create(text: "Shared from Photos", now: now + 4000, in: ModelContext(container))
        }
        try seedOldStore()
        let original = try copyOfOld()

        #expect(try launch().map(\.text) == ["Shared from Photos"])
        #expect(!exists(moveRecord))
        #expect(oldIsUnchanged(since: original))
    }

    // MARK: opening at launch

    /// Opens the store as the app's launch does, with `newDirectory` standing in for the App Group, and
    /// returns every post in it.
    func launchInBackground(group newDirectory: URL?) async throws -> [PostSnapshot] {
        let container = try await StoreMove.openInBackground(
            oldStore: old.appending(path: "InnerFeed.store"), newDirectory: newDirectory
        ) { try InnerFeedStore.container(at: $0) }
        return try PostSnapshot.all(in: container)
    }

    @Test func theStoreOpensOffTheMainThread() async throws {
        let openedOnMainThread = try await StoreMove.openInBackground(
            oldStore: old.appending(path: "InnerFeed.store"), newDirectory: newDirectory
        ) { _ in Thread.isMainThread }
        #expect(!openedOnMainThread)
    }

    @Test func withoutTheAppGroupTheOldStoreOpensWhereItIs() async throws {
        let seeded = try seedOldStore()

        #expect(try await launchInBackground(group: nil) == seeded)
        #expect(!exists(root.appending(path: "group")))
        #expect(exists(old.appending(path: "InnerFeed.store")))

        // Once the App Group is there, the next launch moves the store.
        #expect(try await launchInBackground(group: newDirectory) == seeded)
        #expect(exists(moveRecord))
        #expect(try contents(of: old).isEmpty)
    }

    // MARK: fresh install

    @Test func aFreshInstallOpensAnEmptyStoreInTheGroup() throws {
        do {
            let container = try move.run { try InnerFeedStore.container(at: $0) }
            let context = ModelContext(container)
            #expect(try context.fetch(FetchDescriptor<Post>()).isEmpty)
            try Post.create(text: "First post", now: now, in: context)
        }
        #expect(exists(newDirectory.appending(path: "InnerFeed.store")))
        #expect(!exists(moveRecord))
        #expect(try contents(of: old).isEmpty)

        #expect(try launch().map(\.text) == ["First post"])
        #expect(!exists(moveRecord))
        #expect(try contents(of: old).isEmpty)
    }
}
