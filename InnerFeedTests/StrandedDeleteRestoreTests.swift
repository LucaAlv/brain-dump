import Foundation
import SwiftData
import Testing

/// A post restored on one device survives the return of the device that asked for its delete, whatever that
/// device does first.
///
/// Two file stores stand in for the two devices, A asking and B restoring. The tests carry the changes
/// between them by hand, and assume that a synced delete beats another device's change to the same record.
/// Apple doesn't document that; only two signed devices can confirm it.
@Suite("Restoring a stranded delete, on two devices")
final class StrandedDeleteRestoreTests {
    nonisolated let root: URL
    let containers: [ModelContainer]
    let a: ModelContext
    let b: ModelContext
    /// The post both devices start with, and every record it consists of.
    let original: PostSnapshot
    let originalRecords: Set<UUID>
    let now = Date(timeIntervalSince1970: 1_795_000_000)
    let twoDays: TimeInterval = 2 * 86_400
    let installA = "A"

    init() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "StrandedDeleteRestore-\(UUID().uuidString)")
        self.root = root
        containers = try ["a", "b"].map {
            try FileManager.default.createDirectory(at: root.appending(path: $0), withIntermediateDirectories: true)
            return try InnerFeedStore.container(at: root.appending(path: "\($0)/InnerFeed.store"))
        }
        a = ModelContext(containers[0])
        b = ModelContext(containers[1])
        let post = try #require(try Post.create(
            text: "Keep me", photos: [TestImages.noisyPhoto(width: 900, height: 700)], now: now - 60, in: a
        ))
        try post.edit(text: "Keep me, please", now: now - 30, in: a)
        original = PostSnapshot(post)
        originalRecords = Set([post.id] + post.history.map(\.id) + post.photos.map(\.id))
        try Self.importPosts(from: a, to: b)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    // MARK: sync, by hand

    /// Brings every post of one device to the other, record by record, with its history, photos and request.
    static func importPosts(from: ModelContext, to: ModelContext) throws {
        for source in try from.fetch(FetchDescriptor<Post>()) {
            let target: Post
            if let known = try Post.withID(source.id, in: to) {
                target = known
            } else {
                target = Post(text: source.text, now: source.createdAt)
                target.id = source.id
                to.insert(target)
            }
            target.text = source.text
            target.updatedAt = source.updatedAt
            target.kindRaw = source.kindRaw
            target.isStarred = source.isStarred
            target.deletionRequestedAt = source.deletionRequestedAt
            target.deletionRequestedBy = source.deletionRequestedBy
            for event in source.history where !target.history.contains(where: { $0.id == event.id }) {
                let copy = PostEvent(event.kind, date: event.date, previousText: event.previousText, newValue: event.newValue)
                copy.id = event.id
                target.events?.append(copy)
            }
            for photo in source.photos where !target.photos.contains(where: { $0.id == photo.id }) {
                let copy = Attachment(copying: photo)
                copy.id = photo.id
                target.attachments?.append(copy)
            }
        }
        try to.save()
    }

    /// Once the original is gone on one device, removes each record it consisted of from the other: the
    /// cascade exports a delete for the history and photos too. Call it before the device that deleted imports
    /// anything: a delete, once made, wins.
    func importDelete(from: ModelContext, to: ModelContext) throws {
        guard try Post.withID(original.id, in: from) == nil else { return }
        let records = originalRecords
        for post in try to.fetch(FetchDescriptor<Post>(predicate: #Predicate { records.contains($0.id) })) { to.delete(post) }
        for event in try to.fetch(FetchDescriptor<PostEvent>(predicate: #Predicate { records.contains($0.id) })) { to.delete(event) }
        for photo in try to.fetch(FetchDescriptor<Attachment>(predicate: #Predicate { records.contains($0.id) })) { to.delete(photo) }
        try to.save()
    }

    /// B's restore reaches A: the fresh copy, and the delete of the original.
    func aImportsTheRestore() throws {
        try Self.importPosts(from: b, to: a)
        try importDelete(from: b, to: a)
    }

    // MARK: steps

    func aAsks() throws {
        try #require(try Post.withID(original.id, in: a)).requestDeletion(now: now, by: installA, in: a)
        try Self.importPosts(from: a, to: b)
    }

    func bRestores() throws {
        try #require(try Post.restoreStranded(original.id, now: now + twoDays, in: b) != nil)
    }

    /// Reads both stores through newly opened containers, as the next launch would.
    func expectOneWholePostOnBothDevices() throws {
        for device in ["a", "b"] {
            let directory = root.appending(path: device)
            let posts = try PostSnapshot.all(in: InnerFeedStore.container(at: directory.appending(path: "InnerFeed.store")))
            #expect(posts.count == 1, "on \(device)")
            #expect(posts.allSatisfy { $0.deletionRequestedAt == nil }, "on \(device)")
            #expect(posts.map(StrandedDeleteTests.Content.init) == [StrandedDeleteTests.Content(original)], "on \(device)")
            // The photo is one of those stored outside the database.
            let external = directory.appending(path: ".InnerFeed_SUPPORT/_EXTERNAL_DATA").path
            #expect(try !FileManager.default.contentsOfDirectory(atPath: external).isEmpty, "on \(device)")
        }
    }

    // MARK: the four orders

    @Test func whenTheAskingDeviceSweepsBeforeItHearsOfTheRestore() throws {
        try aAsks()
        try bRestores()
        try Post.sweepDeletions(now: now + twoDays, install: installA, in: a)
        try importDelete(from: a, to: b)
        try aImportsTheRestore()
        try expectOneWholePostOnBothDevices()
    }

    @Test func whenTheAskingDeviceHearsOfTheRestoreBeforeItSweeps() throws {
        try aAsks()
        try bRestores()
        try aImportsTheRestore()
        try Post.sweepDeletions(now: now + twoDays, install: installA, in: a)
        try importDelete(from: a, to: b)
        try expectOneWholePostOnBothDevices()
    }

    /// Not a launch: A was suspended inside the undo window, and its timer fires when it resumes.
    @Test func whenTheAskingDeviceResumesAndItsTimerFires() throws {
        var requests = DeleteRequests(install: installA)
        try requests.delete(try #require(try Post.withID(original.id, in: a)), now: now, in: a)
        try Self.importPosts(from: a, to: b)
        try bRestores()
        try requests.finish(now: now + twoDays, in: a)
        try importDelete(from: a, to: b)
        try aImportsTheRestore()
        try expectOneWholePostOnBothDevices()
    }

    /// A deleted the post in time but was offline, so B had only the request until after the restore.
    @Test func whenTheAskingDeviceHadAlreadyDeletedButExportsItLate() throws {
        var requests = DeleteRequests(install: installA)
        try requests.delete(try #require(try Post.withID(original.id, in: a)), now: now, in: a)
        try Self.importPosts(from: a, to: b)
        try requests.finish(now: now + Post.undoWindow, in: a)
        try bRestores()
        try importDelete(from: a, to: b)
        try aImportsTheRestore()
        try expectOneWholePostOnBothDevices()
    }
}
