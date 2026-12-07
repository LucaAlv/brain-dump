import Foundation
import SwiftData
import Testing

@Suite("Post operations")
struct PostOperationsTests {
    let store: TestStore
    let now = Date(timeIntervalSince1970: 1_795_000_000)

    init() throws { store = try TestStore() }

    var context: ModelContext { store.context }

    func visiblePosts() throws -> [Post] { try context.fetch(Post.visibleDescriptor) }

    // MARK: create

    @Test func createSavesTheTrimmedTextAtTheGivenTime() throws {
        let post = try #require(try Post.create(text: "  Office days make me happier\n", now: now, in: context))
        #expect(post.text == "Office days make me happier")
        #expect(post.createdAt == now)
        #expect(post.kind == .untyped)
        #expect(!post.isStarred)
        #expect(try visiblePosts().map(\.text) == ["Office days make me happier"])
        #expect(!context.hasChanges)
    }

    @Test(arguments: ["", " \n\t "])
    func createRefusesEmptyOrWhitespaceText(_ text: String) throws {
        #expect(try Post.create(text: text, now: now, in: context) == nil)
        #expect(try visiblePosts().isEmpty)
    }

    @Test func createCanSetTheTypeAndStarAtCapture() throws {
        let post = try #require(try Post.create(text: "Work from the office more", kind: .learning, isStarred: true, now: now, in: context))
        #expect(post.kind == .learning)
        #expect(post.isStarred)
    }

    @Test func createStartsTheHistoryWithACreatedEvent() throws {
        let post = try #require(try Post.create(text: "An idea", now: now, in: context))
        #expect(post.history.map(\.kind) == [.created])
        #expect(post.history.first?.date == now)
    }

    // MARK: edit

    @Test func editReplacesTheTextAndKeepsTheOldWordingInHistory() throws {
        let post = try #require(try Post.create(text: "Office days are better", now: now, in: context))
        let later = now.addingTimeInterval(3600)
        try post.edit(text: " Office days make me happier ", now: later, in: context)
        #expect(post.text == "Office days make me happier")
        #expect(post.createdAt == now)
        #expect(post.updatedAt == later)
        #expect(post.history.map(\.kind) == [.created, .edited])
        #expect(post.history.last?.previousText == "Office days are better")
        #expect(!context.hasChanges)
    }

    @Test func editWithTheSameWordsChangesNothing() throws {
        let post = try #require(try Post.create(text: "Same words", now: now, in: context))
        try post.edit(text: "Same words  ", now: now.addingTimeInterval(60), in: context)
        #expect(post.updatedAt == now)
        #expect(post.history.map(\.kind) == [.created])
    }

    @Test func lastEditedAtIsTheTimeOfTheLastTextEditNotOfStarOrTypeChanges() throws {
        let post = try #require(try Post.create(text: "First wording", now: now, in: context))
        #expect(post.lastEditedAt == nil)

        try post.setStarred(true, now: now.addingTimeInterval(60), in: context)
        #expect(post.lastEditedAt == nil)

        let edited = now.addingTimeInterval(120)
        try post.edit(text: "Second wording", now: edited, in: context)
        try post.setKind(.idea, now: now.addingTimeInterval(180), in: context)
        try post.setStarred(false, now: now.addingTimeInterval(240), in: context)
        #expect(post.lastEditedAt == edited)
    }

    @Test func editCannotEmptyAPostThatHasNoPhotos() throws {
        let post = try #require(try Post.create(text: "Keep me", now: now, in: context))
        try post.edit(text: " \n", now: now.addingTimeInterval(60), in: context)
        #expect(post.text == "Keep me")
        #expect(post.history.map(\.kind) == [.created])
    }

    // MARK: type and star

    @Test func setKindChangesTheTypeAndLogsItOnlyWhenItChanges() throws {
        let post = try #require(try Post.create(text: "Maybe a startup", now: now, in: context))
        let later = now.addingTimeInterval(60)
        try post.setKind(.idea, now: later, in: context)
        try post.setKind(.idea, now: later.addingTimeInterval(60), in: context)
        #expect(post.kind == .idea)
        #expect(post.updatedAt == later)
        #expect(post.history.map(\.kind) == [.created, .retyped])
        #expect(post.history.last?.newValue == "idea")
        #expect(!context.hasChanges)
    }

    @Test func setStarredStarsAndUnstarsAndLogsOnlyChanges() throws {
        let post = try #require(try Post.create(text: "Worth another look", now: now, in: context))
        try post.setStarred(true, now: now.addingTimeInterval(60), in: context)
        try post.setStarred(true, now: now.addingTimeInterval(120), in: context)
        #expect(post.isStarred)
        try post.setStarred(false, now: now.addingTimeInterval(180), in: context)
        #expect(!post.isStarred)
        #expect(post.history.map(\.kind) == [.created, .starred, .starred])
        #expect(post.history.map(\.newValue) == [nil, "true", "false"])
        #expect(!context.hasChanges)
    }

    // MARK: delete

    @Test func requestDeletionHidesThePostUntilUndone() throws {
        let post = try #require(try Post.create(text: "Oops", now: now, in: context))
        try post.requestDeletion(now: now, in: context)
        #expect(try visiblePosts().isEmpty)
        try post.undoDeletion(in: context)
        #expect(try visiblePosts().map(\.text) == ["Oops"])
        #expect(!context.hasChanges)
    }

    @Test func sweepDeletesOnlyPostsWhoseUndoWindowHasPassed() throws {
        let old = try #require(try Post.create(text: "Old mistake", now: now, in: context))
        let fresh = try #require(try Post.create(text: "Just deleted", now: now.addingTimeInterval(1), in: context))
        _ = try #require(try Post.create(text: "Kept", now: now.addingTimeInterval(2), in: context))
        try old.requestDeletion(now: now.addingTimeInterval(10), in: context)
        try fresh.requestDeletion(now: now.addingTimeInterval(12), in: context)

        try Post.sweepDeletions(now: now.addingTimeInterval(15), in: context)
        try fresh.undoDeletion(in: context)

        #expect(try visiblePosts().map(\.text) == ["Kept", "Just deleted"])
        // The deleted post's history goes with it: only the two survivors' created events remain.
        #expect(try context.fetchCount(FetchDescriptor<PostEvent>()) == 2)
        #expect(!context.hasChanges)
    }

    // MARK: photos

    func photo(width: Int) throws -> PreparedPhoto {
        try #require(PreparedPhoto(imageData: try TestImages.png(width: width, height: 100)))
    }

    @Test func createKeepsPhotosInOrderAndAllowsAPostWithoutText() throws {
        let photos = try [photo(width: 100), photo(width: 200), photo(width: 300)]
        let post = try #require(try Post.create(text: "  ", photos: photos, now: now, in: context))
        #expect(post.text == "")
        #expect(post.photos.map(\.pixelWidth) == [100, 200, 300])
        #expect(try visiblePosts().count == 1)
    }

    @Test func createKeepsAtMostFourPhotos() throws {
        let photos = try [100, 200, 300, 400, 500].map { try photo(width: $0) }
        let post = try #require(try Post.create(text: "A walk", photos: photos, now: now, in: context))
        #expect(post.photos.map(\.pixelWidth) == [100, 200, 300, 400])
    }

    @Test func editCanClearTheTextOfAPostWithPhotos() throws {
        let post = try #require(try Post.create(text: "Sunset caption", photos: [photo(width: 100)], now: now, in: context))
        try post.edit(text: "", now: now.addingTimeInterval(60), in: context)
        #expect(post.text == "")
        #expect(post.history.last?.previousText == "Sunset caption")
    }
}
