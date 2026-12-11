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

    /// Two devices edit the same post offline. iCloud keeps one device's text, but each edit's history
    /// keeps the wording it saved, so the other text isn't lost.
    @Test func eachEditKeepsTheWordingItSavedInHistory() throws {
        let post = try #require(try Post.create(text: "Original", now: now, in: context))
        try post.edit(text: "Edited on the iPhone", now: now + 1, in: context)
        try post.edit(text: " Edited on the Mac ", now: now + 2, in: context)
        #expect(post.history.filter { $0.kind == .edited }.map(\.newValue) == ["Edited on the iPhone", "Edited on the Mac"])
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

    // A detail screen saves what was typed into a field that showed `typedOver`. Meanwhile another device
    // may have edited the post.

    /// Leaving a detail screen nobody typed in saves nothing, so the other device's edit stays.
    @Test func anUntouchedFieldNeverOverwritesALaterEdit() throws {
        let post = try #require(try Post.create(text: "First wording", now: now, in: context))
        try post.edit(text: "Edited on the Mac", now: now + 10, in: context)

        try post.edit(text: "First wording", typedOver: "First wording", now: now + 20, in: context)
        #expect(post.text == "Edited on the Mac")
        #expect(post.history.map(\.kind) == [.created, .edited])
        #expect(!context.hasChanges)
    }

    /// Saving trims the text, so a space or newline typed at either end is not typing: it never writes the
    /// screen's old wording over the other device's edit.
    @Test func whitespaceAroundAnUntouchedFieldNeverOverwritesALaterEdit() throws {
        let post = try #require(try Post.create(text: "First wording", now: now, in: context))
        try post.edit(text: "Edited on the Mac", now: now + 10, in: context)

        try post.edit(text: "First wording \n", typedOver: "First wording", now: now + 20, in: context)
        #expect(post.text == "Edited on the Mac")
        #expect(post.history.map(\.kind) == [.created, .edited])
    }

    /// What was typed is saved, even over the other device's edit, which history keeps.
    @Test func whatWasTypedIsSavedOverALaterEdit() throws {
        let post = try #require(try Post.create(text: "First wording", now: now, in: context))
        try post.edit(text: "Edited on the Mac", now: now + 10, in: context)

        try post.edit(text: "Typed on the iPhone", typedOver: "First wording", now: now + 20, in: context)
        #expect(post.text == "Typed on the iPhone")
        #expect(post.history.last?.previousText == "Edited on the Mac")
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

    /// The installs of the app that ask for deletes: this one and another device's.
    let iPhone = "iPhone install"
    let mac = "Mac install"
    let day: TimeInterval = 86_400

    /// A post whose delete `install` asked for at `requestedAt`.
    func deletedPost(_ text: String, requestedAt: Date, by install: String? = nil) throws -> Post {
        let post = try #require(try Post.create(text: text, now: now, in: context))
        try post.requestDeletion(now: requestedAt, by: install ?? iPhone, in: context)
        return post
    }

    /// Every post in the store, hidden or not, by text.
    func allTexts() throws -> [String] {
        try context.fetch(FetchDescriptor<Post>(sortBy: [SortDescriptor(\.text)])).map(\.text)
    }

    /// Deletes the post through a second context on the same store and saves, as an import of another
    /// device's delete does. The test's own context still holds the post it fetched before.
    func deleteElsewhere(_ id: UUID) throws {
        let other = ModelContext(store.container)
        for post in try other.fetch(FetchDescriptor<Post>(predicate: #Predicate { $0.id == id })) {
            other.delete(post)
        }
        try other.save()
    }

    @Test func requestDeletionHidesThePost() throws {
        let post = try #require(try Post.create(text: "Oops", now: now, in: context))
        try post.requestDeletion(now: now, by: iPhone, in: context)
        #expect(try visiblePosts().isEmpty)
        #expect(post.deletionRequestedBy == iPhone)
        #expect(try allTexts() == ["Oops"])
        #expect(!context.hasChanges)
    }

    /// The detail screen looks its post up by id and closes once the lookup finds nothing: when this device
    /// or another hides the post, or another device's delete arrives.
    @Test func aPostLookedUpByIdIsGoneOnceHiddenOrDeleted() throws {
        func lookUp(_ id: UUID) throws -> [String] {
            try context.fetch(FetchDescriptor(predicate: Post.visiblePredicate(id: id))).map(\.text)
        }
        let shown = try #require(try Post.create(text: "Shown", now: now, in: context))
        let hidden = try deletedPost("Hidden", requestedAt: now)
        let gone = try #require(try Post.create(text: "Deleted on another device", now: now, in: context))
        try deleteElsewhere(gone.id)

        #expect(try lookUp(shown.id) == ["Shown"])
        #expect(try lookUp(hidden.id).isEmpty)
        #expect(try lookUp(gone.id).isEmpty)
    }

    /// When another device hides the post on screen, the detail screen closes and saves what was typed into
    /// the hidden post, so an undo of that delete brings the post back with the typing.
    @Test func typingSavedIntoAPostAnotherDeviceHidComesBackWithItsUndo() throws {
        let post = try #require(try Post.create(text: "First wording", now: now, in: context))
        try post.requestDeletion(now: now + 10, by: mac, in: context)

        let hidden = try #require(try Post.withID(post.id, in: context))
        try hidden.edit(text: "Typed on the iPhone", typedOver: "First wording", now: now + 12, in: context)
        #expect(try Post.undoDeletion(of: post.id, in: context))
        #expect(try visiblePosts().map(\.text) == ["Typed on the iPhone"])
    }

    /// A post another device's delete removed can't be found, so there is nothing to save into.
    @Test func aPostDeletedElsewhereIsNotFoundById() throws {
        let gone = try #require(try Post.create(text: "Deleted on another device", now: now, in: context))
        try deleteElsewhere(gone.id)
        #expect(try Post.withID(gone.id, in: context) == nil)
    }

    // The window that asked for a delete finishes it once its undo window has passed.

    @Test func finishingDeletesAPostOnceItsUndoWindowHasPassed() throws {
        let post = try deletedPost("Oops", requestedAt: now)
        #expect(try Post.finishDeletions(of: [post.id], install: iPhone, now: now + 4.9, in: context) == [post.id])
        #expect(try allTexts() == ["Oops"])
        #expect(try Post.finishDeletions(of: [post.id], install: iPhone, now: now + 5, in: context) == [])
        #expect(try allTexts().isEmpty)
        #expect(!context.hasChanges)
    }

    /// Another device's delete stays undoable there.
    @Test func finishingDeletesOnlyTheGivenPosts() throws {
        let mine = try deletedPost("Mine", requestedAt: now)
        _ = try deletedPost("Another device's", requestedAt: now)
        try Post.finishDeletions(of: [mine.id], install: iPhone, now: now + 10, in: context)
        #expect(try allTexts() == ["Another device's"])
    }

    /// Two deletes 2 s apart: the window's one timer fires 5 s after the second, and both go.
    @Test func finishingTwoQuickDeletesTogether() throws {
        let first = try deletedPost("First", requestedAt: now)
        let second = try deletedPost("Second", requestedAt: now + 2)
        #expect(try Post.finishDeletions(of: [first.id, second.id], install: iPhone, now: now + 7, in: context) == [])
        #expect(try allTexts().isEmpty)
    }

    @Test func finishingKeepsThePostsStillInsideTheirWindow() throws {
        let first = try deletedPost("First", requestedAt: now)
        let second = try deletedPost("Second", requestedAt: now + 2)
        #expect(try Post.finishDeletions(of: [first.id, second.id], install: iPhone, now: now + 6, in: context) == [second.id])
        #expect(try allTexts() == ["Second"])
    }

    /// An undone delete, a post the store never had, and one another device already deleted.
    @Test func finishingSkipsPostsNoLongerWaitingToBeDeleted() throws {
        let undone = try deletedPost("Undone", requestedAt: now)
        try #require(try Post.undoDeletion(of: undone.id, in: context))
        let gone = try deletedPost("Deleted on another device", requestedAt: now)
        try deleteElsewhere(gone.id)

        #expect(try Post.finishDeletions(of: [undone.id, UUID(), gone.id], install: iPhone, now: now + 10, in: context) == [])
        #expect(try allTexts() == ["Undone"])
        #expect(!context.hasChanges)
    }

    /// The Mac deleted the same post meanwhile, on a clock behind this one's: that delete is the Mac's to
    /// finish or undo, so this window's timer leaves it.
    @Test func finishingLeavesADeleteAnotherDeviceMadeSince() throws {
        let post = try deletedPost("Deleted on both", requestedAt: now)
        try post.requestDeletion(now: now - 60, by: mac, in: context)

        #expect(try Post.finishDeletions(of: [post.id], install: iPhone, now: now + 5, in: context) == [])
        #expect(try allTexts() == ["Deleted on both"])
    }

    @Test func finishingDeletesThePostsHistoryAndPhotos() throws {
        let post = try #require(try Post.create(text: "Sunset", photos: [photo(width: 100)], now: now, in: context))
        try post.setStarred(true, now: now + 1, in: context)
        try post.requestDeletion(now: now + 2, by: iPhone, in: context)
        try Post.create(text: "Kept", now: now, in: context)

        try Post.finishDeletions(of: [post.id], install: iPhone, now: now + 7, in: context)
        #expect(try allTexts() == ["Kept"])
        #expect(try context.fetchCount(FetchDescriptor<PostEvent>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<Attachment>()) == 0)
    }

    // The launch sweep, and each window's timer, finish this install's own requests once their undo window
    // has passed, so a delete made just before the app closed lands at the next launch. Another device's
    // request is left to that device, which may have undone it without this one hearing yet.

    /// The app was closed inside the undo window: the next launch deletes the post.
    @Test func sweepDeletesThisInstallsRequestsOnceTheirUndoWindowHasPassed() throws {
        _ = try deletedPost("Deleted before closing the app", requestedAt: now)
        _ = try deletedPost("Just deleted", requestedAt: now + 1)
        try Post.create(text: "Kept", now: now, in: context)

        try Post.sweepDeletions(now: now + 5, install: iPhone, in: context)
        #expect(try allTexts() == ["Just deleted", "Kept"])
        // The deleted post's history goes with it.
        #expect(try context.fetchCount(FetchDescriptor<PostEvent>()) == 2)
        #expect(!context.hasChanges)
    }

    /// This device saw the Mac's request but maybe not its undo, which can arrive any time later, even
    /// after this device has been put away for months.
    @Test func sweepNeverDeletesAnotherDevicesRequest() throws {
        _ = try deletedPost("Deleted on the Mac", requestedAt: now, by: mac)
        try Post.sweepDeletions(now: now + 365 * day, install: iPhone, in: context)
        #expect(try allTexts() == ["Deleted on the Mac"])
    }

    /// A request from before requests named their install (M1, one device) is this device's.
    @Test func sweepTreatsARequestWithoutAnInstallAsItsOwn() throws {
        let post = try #require(try Post.create(text: "Deleted in M1", now: now, in: context))
        post.deletionRequestedAt = now
        try context.save()
        try Post.sweepDeletions(now: now + 5, install: iPhone, in: context)
        #expect(try allTexts().isEmpty)
    }

    /// The request was stamped on a clock ahead of this one's.
    @Test func sweepKeepsARequestStampedInItsFuture() throws {
        _ = try deletedPost("Requested on a clock that's ahead", requestedAt: now + 3600)
        try Post.sweepDeletions(now: now, install: iPhone, in: context)
        #expect(try allTexts() == ["Requested on a clock that's ahead"])
    }

    // Undo works by id: another device may have deleted the post meanwhile.

    @Test func undoRestoresAPostWaitingToBeDeleted() throws {
        let post = try deletedPost("Oops", requestedAt: now)
        #expect(try Post.undoDeletion(of: post.id, in: context))
        #expect(try visiblePosts().map(\.text) == ["Oops"])
        #expect(post.deletionRequestedBy == nil)
        #expect(!context.hasChanges)
    }

    @Test func undoOfAPostDeletedOnAnotherDeviceDoesNothing() throws {
        let post = try deletedPost("Oops", requestedAt: now)
        try deleteElsewhere(post.id)
        #expect(try !Post.undoDeletion(of: post.id, in: context))
        #expect(try allTexts().isEmpty)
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
