import Foundation
import SQLite3
import SwiftData
import Testing

/// Posting when the store refuses the save, on the context the composer uses: the container's main one,
/// which saves by itself whatever is pending in it.
@Suite("Failed save")
@MainActor
final class FailedSaveTests {
    let root: URL
    let container: ModelContainer
    let now = Date(timeIntervalSince1970: 1_795_000_000)

    init() throws {
        root = FileManager.default.temporaryDirectory.appending(path: "FailedSaveTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        container = try InnerFeedStore.container(at: root.appending(path: "InnerFeed.store"))
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    var context: ModelContext { container.mainContext }

    /// The person taps Post again after a failed save.
    @Test func postingAgainAfterAFailedSaveMakesOnePost() throws {
        let photo = try #require(PreparedPhoto(imageData: try TestImages.png(width: 10, height: 20)))
        try whileSavesFail {
            #expect(throws: (any Error).self) {
                try Post.create(text: "An idea", photos: [photo], now: now, in: context)
            }
        }

        try Post.create(text: "An idea", photos: [photo], now: now, in: context)

        #expect(try saved(Post.self).map(\.text) == ["An idea"])
        #expect(try saved(PostEvent.self).count == 1)
        #expect(try saved(Attachment.self).count == 1)
    }

    /// The main context saves what is pending by itself, so a post that said it failed must not turn up later.
    @Test func aFailedPostIsNotSavedLater() throws {
        let photo = try #require(PreparedPhoto(imageData: try TestImages.png(width: 10, height: 20)))
        try whileSavesFail {
            #expect(throws: (any Error).self) {
                try Post.create(text: "An idea", photos: [photo], now: now, in: context)
            }
        }

        #expect(try context.fetch(Post.visibleDescriptor).isEmpty)
        try context.save()

        #expect(try saved(Post.self).isEmpty)
        #expect(try saved(PostEvent.self).isEmpty)
        #expect(try saved(Attachment.self).isEmpty)
    }

    /// The context is shared, so something else may be waiting in it to be saved.
    @Test func aFailedPostLeavesOtherPendingChangesAlone() throws {
        let earlier = try #require(try Post.create(text: "Earlier", now: now, in: context))
        earlier.text = "Earlier, reworded"
        try whileSavesFail {
            #expect(throws: (any Error).self) { try Post.create(text: "An idea", now: now, in: context) }
        }

        try context.save()

        #expect(try saved(Post.self).map(\.text) == ["Earlier, reworded"])
    }

    /// What reached the store, read through a context that has nothing pending.
    private func saved<Model: PersistentModel>(_ type: Model.Type) throws -> [Model] {
        try ModelContext(container).fetch(FetchDescriptor<Model>())
    }

    /// Takes the posts' table away meanwhile, so SQLite refuses a save with an ordinary error, as a full disk does.
    private func whileSavesFail(_ body: () throws -> Void) throws {
        try run("ALTER TABLE ZPOST RENAME TO ZAWAY")
        try body()
        try run("ALTER TABLE ZAWAY RENAME TO ZPOST")
    }

    private func run(_ sql: String) throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        try #require(sqlite3_open(root.appending(path: "InnerFeed.store").path, &database) == SQLITE_OK)
        try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
    }
}
