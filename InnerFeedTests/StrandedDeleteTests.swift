import Foundation
import SwiftData
import Testing

/// Deletes no device finished (`StrandedDelete`): which posts count, and what Delete Now and Restore do.
@Suite("Stranded deletes")
struct StrandedDeleteTests {
    let store: TestStore
    let now = Date(timeIntervalSince1970: 1_795_000_000)
    let day: TimeInterval = 86_400

    init() throws { store = try TestStore() }

    var context: ModelContext { store.context }

    /// A post whose delete `install` asked for at `requestedAt`.
    @discardableResult
    func hiddenPost(_ text: String, requestedAt: Date, by install: String? = "Lost install") throws -> Post {
        let post = try #require(try Post.create(text: text, now: now - 10 * day, in: context))
        post.deletionRequestedAt = requestedAt
        post.deletionRequestedBy = install
        try context.save()
        return post
    }

    func hidden() throws -> [Post] {
        try context.fetch(FetchDescriptor(predicate: Post.hiddenPredicate))
    }

    // MARK: which posts are stranded

    @Test func onlyRequestsMoreThanADayAwayAreStrandedLatestFirst() throws {
        try hiddenPost("Two days old", requestedAt: now - 2 * day)
        try hiddenPost("Just over a day old", requestedAt: now - day - 1)
        try hiddenPost("Exactly a day old", requestedAt: now - day)
        try hiddenPost("An hour old", requestedAt: now - 3600)
        try hiddenPost("An hour ahead", requestedAt: now + 3600)
        try hiddenPost("Two days ahead", requestedAt: now + 2 * day)
        try Post.create(text: "Visible", now: now - 10 * day, in: context)

        #expect(Post.stranded(try hidden(), now: now).map(\.text) == [
            "Two days ahead", "Just over a day old", "Two days old",
        ])
    }

    @Test func itDoesNotMatterWhichInstallAsked() throws {
        try hiddenPost("Mine", requestedAt: now - 2 * day, by: "This install")
        try hiddenPost("Another's", requestedAt: now - 3 * day, by: "Another install")
        try hiddenPost("Nobody's", requestedAt: now - 4 * day, by: nil)

        #expect(Post.stranded(try hidden(), now: now).map(\.text) == ["Mine", "Another's", "Nobody's"])
    }

    // MARK: Delete Now

    /// The actions save in a context of their own, so read the store in a new one.
    func stored() throws -> [PostSnapshot] { try PostSnapshot.all(in: store.container) }

    func count<Model: PersistentModel>(_ model: Model.Type) throws -> Int {
        try ModelContext(store.container).fetchCount(FetchDescriptor<Model>())
    }

    @Test func deleteNowRemovesThePostWithItsHistoryAndPhotosOnly() throws {
        let photo = try #require(PreparedPhoto(imageData: TestImages.png(width: 40, height: 30)))
        let stranded = try #require(try Post.create(text: "Gone", photos: [photo, photo], now: now - 9 * day, in: context))
        try stranded.edit(text: "Gone for good", now: now - 8 * day, in: context)
        try stranded.requestDeletion(now: now - 2 * day, by: "Lost install", in: context)
        try Post.create(text: "Stays", photos: [photo], now: now - 9 * day, in: context)
        try hiddenPost("Also stranded", requestedAt: now - 2 * day)

        #expect(try Post.deleteStranded(stranded.id, now: now, in: context))

        #expect(try stored().map(\.text).sorted() == ["Also stranded", "Stays"])
        #expect(try count(PostEvent.self) == 2)
        #expect(try count(Attachment.self) == 1)
    }

    // MARK: Restore

    /// The post as a `PostSnapshot` sees it, apart from its id and its delete request.
    struct Content: Equatable {
        let createdAt: Date
        let updatedAt: Date
        let text: String
        let kind: String
        let isStarred: Bool
        let history: [PostSnapshot.Event]
        let photos: [PostSnapshot.Photo]

        init(_ post: PostSnapshot) {
            createdAt = post.createdAt
            updatedAt = post.updatedAt
            text = post.text
            kind = post.kind
            isStarred = post.isStarred
            history = post.history
            photos = post.photos
        }
    }

    @Test func restoreBringsEverythingBackAsAFreshCopy() throws {
        let post = try #require(try Post.create(
            text: "Office days are better",
            photos: [TestImages.noisyPhoto(width: 60, height: 40), TestImages.noisyPhoto(width: 30, height: 50)],
            now: now - 9 * day, in: context
        ))
        try post.edit(text: "Office days make me happier", now: now - 8 * day, in: context)
        try post.setKind(.learning, now: now - 7 * day, in: context)
        try post.setStarred(true, now: now - 6 * day, in: context)
        try post.requestDeletion(now: now - 2 * day, by: "Lost install", in: context)
        let before = try #require(try stored().first)
        let oldEvents = Set(post.history.map(\.id)), oldPhotos = Set(post.photos.map(\.id))

        let newID = try #require(try Post.restoreStranded(before.id, now: now, in: context))

        let after = try stored()
        #expect(after.map(\.id) == [newID])
        #expect(newID != before.id)
        #expect(after.first?.deletionRequestedAt == nil)
        #expect(after.first?.deletionRequestedBy == nil)
        #expect(after.map(Content.init) == [Content(before)])
        #expect(before.history.count == 4)
        #expect(before.photos.count == 2)

        // New records, and none left over: the asking device's late delete names the old ones.
        let fresh = ModelContext(store.container)
        let events = try fresh.fetch(FetchDescriptor<PostEvent>()), photos = try fresh.fetch(FetchDescriptor<Attachment>())
        #expect(events.count == 4)
        #expect(photos.count == 2)
        #expect(oldEvents.isDisjoint(with: events.map(\.id)))
        #expect(oldPhotos.isDisjoint(with: photos.map(\.id)))
    }

    enum Missing: CaseIterable {
        case photoData, createdEvent, createdEventBesideAnUnknownKind, textAndPhoto
    }

    /// Restoring half a post would delete the record that still has the rest elsewhere.
    @Test(arguments: Missing.allCases)
    func restoreRefusesAPostThatHasNotFullyArrived(_ missing: Missing) throws {
        let post = try #require(try Post.create(
            text: "Half here", photos: [TestImages.noisyPhoto(width: 60, height: 40)], now: now - 9 * day, in: context
        ))
        switch missing {
        case .photoData: post.photos[0].imageData = nil
        case .createdEvent: context.delete(try #require(post.history.first))
        case .createdEventBesideAnUnknownKind: post.history[0].kindRaw = "resurfaced"
        case .textAndPhoto:
            post.text = ""
            context.delete(post.photos[0])
        }
        try post.requestDeletion(now: now - 2 * day, by: "Lost install", in: context)
        let before = try stored()

        #expect(!post.hasFullyArrived)
        #expect(throws: Post.StillArriving.self) { try Post.restoreStranded(post.id, now: now, in: context) }
        #expect(try stored() == before)
    }

    @Test func aPhotoWithoutTextOrTextWithoutAPhotoIsWhole() throws {
        let photo = try TestImages.noisyPhoto(width: 60, height: 40)
        #expect(try #require(try Post.create(text: "", photos: [photo], now: now, in: context)).hasFullyArrived)
        #expect(try #require(try Post.create(text: "Just text", now: now, in: context)).hasFullyArrived)
    }

    /// A post written by a newer version of the app, restored by this one.
    @Test func restoreKeepsKindsThisVersionDoesNotKnow() throws {
        let post = try hiddenPost("From the future", requestedAt: now - 2 * day)
        post.kindRaw = "question"
        let event = PostEvent(.edited, date: now - 5 * day, newValue: "active")
        event.kindRaw = "resurfaced"
        post.events?.append(event)
        try context.save()

        try Post.restoreStranded(post.id, now: now, in: context)

        let restored = try #require(try stored().first)
        #expect(restored.deletionRequestedAt == nil)
        #expect(restored.kind == "question")
        #expect(restored.history.map(\.kind) == ["created", "resurfaced"])
    }

    /// Everything the copy handles. A new stored property fails this until `restoreStranded` copies it too;
    /// add it here once it does.
    @Test func theCopyHandlesEveryStoredProperty() {
        let stored = Dictionary(uniqueKeysWithValues: InnerFeedStore.schema.entities.map {
            ($0.name, Set($0.attributes.map(\.name) + $0.relationships.map(\.name)))
        })
        #expect(stored == [
            "Post": [
                "id", "createdAt", "updatedAt", "text", "kindRaw", "isStarred",
                "deletionRequestedAt", "deletionRequestedBy", "events", "attachments",
            ],
            "PostEvent": ["id", "date", "kindRaw", "previousText", "newValue", "post"],
            "Attachment": ["id", "imageData", "pixelWidth", "pixelHeight", "order", "post"],
        ])
    }

    // MARK: both actions

    enum Action: CaseIterable {
        case deleteNow, restore

        /// Whether it did anything.
        func run(_ id: UUID, now: Date, in context: ModelContext) throws -> Bool {
            switch self {
            case .deleteNow: try Post.deleteStranded(id, now: now, in: context)
            case .restore: try Post.restoreStranded(id, now: now, in: context) != nil
            }
        }
    }

    /// A row can be stale: another device's change may arrive between showing it and the click.
    @Test(arguments: Action.allCases)
    func aPostThatIsNoLongerStrandedIsLeftAlone(_ action: Action) throws {
        let gone = try hiddenPost("Gone", requestedAt: now - 2 * day)
        let goneID = gone.id
        context.delete(gone)
        try context.save()
        let undone = try hiddenPost("Undone", requestedAt: now - 2 * day)
        try Post.undoDeletion(of: undone.id, in: context)
        let deletedAgain = try hiddenPost("Deleted again", requestedAt: now - 2 * day)
        try deletedAgain.requestDeletion(now: now - 1, by: "This install", in: context)
        let before = try stored()

        #expect(try !action.run(goneID, now: now, in: context))
        #expect(try !action.run(undone.id, now: now, in: context))
        #expect(try !action.run(deletedAgain.id, now: now, in: context))
        #expect(try stored() == before)
    }

    /// A full disk, say. The post stays in the list, whole, and what else was unsaved in the app stays too.
    @Test(arguments: Action.allCases)
    func aFailedSaveChangesNothing(_ action: Action) throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "StrandedDeleteTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let storeURL = root.appending(path: "InnerFeed.store")
        do {
            let seed = try InnerFeedStore.container(at: storeURL)
            let context = ModelContext(seed)
            let post = try #require(try Post.create(
                text: "Stuck", photos: [TestImages.noisyPhoto(width: 900, height: 700)], now: now - 9 * day, in: context
            ))
            try post.requestDeletion(now: now - 2 * day, by: "Lost install", in: context)
            try Post.create(text: "Other", now: now - 8 * day, in: context)
        }
        let readOnly = try ModelContainer(for: InnerFeedStore.schema, configurations: ModelConfiguration(
            "InnerFeed", schema: InnerFeedStore.schema, url: storeURL, allowsSave: false, cloudKitDatabase: .none
        ))
        let app = ModelContext(readOnly)
        app.autosaveEnabled = false
        let posts = try app.fetch(FetchDescriptor<Post>(sortBy: [SortDescriptor(\.createdAt)]))
        try #require(posts.map(\.text) == ["Stuck", "Other"])
        let before = PostSnapshot(posts[0])
        posts[1].text = "Other, being edited"

        #expect(throws: (any Error).self) { try action.run(before.id, now: now, in: app) }

        #expect(PostSnapshot(posts[0]) == before)
        #expect(before.photos.first?.data != nil)
        #expect(try app.fetch(FetchDescriptor(predicate: Post.hiddenPredicate)).map(\.id) == [before.id])
        #expect(posts[1].text == "Other, being edited")
        #expect(app.hasChanges)
        #expect(try PostSnapshot.all(in: readOnly).map(\.text) == ["Stuck", "Other"])
    }
}
