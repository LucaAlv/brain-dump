import Foundation
import SQLite3
import SwiftData
import Testing
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// What a share from another app becomes: the post's text, whether it can be posted, and what the sheet says.
@Suite("Shared content")
struct SharedContentTests {
    let page = URL(string: "https://example.com/page")!
    let now = Date(timeIntervalSince1970: 1_795_000_000)

    // MARK: the post's text

    @Test func aNoteComesFirstThenTheLinkUnderItsTitle() {
        let shared = SharedContent(link: page, contentText: "A page")
        #expect(shared.postText(note: "Read this") == "Read this\n\nA page\nhttps://example.com/page")
    }

    @Test func withoutANoteOnlyWhatWasSharedIsPosted() {
        #expect(SharedContent(link: page, contentText: "A page").postText(note: "") == "A page\nhttps://example.com/page")
        #expect(SharedContent(link: page).postText(note: "") == "https://example.com/page")
    }

    @Test func aNoteComesBeforeASharedPassage() {
        let shared = SharedContent(text: "  A passage.\nIts second line.\n")
        #expect(shared.postText(note: "Remember\n") == "Remember\n\nA passage.\nIts second line.")
    }

    @Test func aBlankNoteLeavesNoGap() {
        #expect(SharedContent(text: "A passage.").postText(note: " \n ") == "A passage.")
    }

    @Test func aPassageComesBeforeItsPagesLink() {
        let shared = SharedContent(text: "A passage.", link: page, contentText: "A page")
        #expect(shared.postText(note: "Why") == "Why\n\nA passage.\n\nA page\nhttps://example.com/page")
    }

    /// Some apps describe the share with the very text or link they share.
    @Test func aTitleThatRepeatsTheTextOrTheLinkIsLeftOut() {
        #expect(SharedContent(text: "A passage.", link: page, contentText: " A passage. ").postText(note: "")
            == "A passage.\n\nhttps://example.com/page")
        #expect(SharedContent(link: page, contentText: "https://example.com/page").postText(note: "")
            == "https://example.com/page")
    }

    @Test func aLinkAlreadyInTheTextIsNotRepeated() {
        #expect(SharedContent(text: "See https://example.com/page.", link: page).postText(note: "")
            == "See https://example.com/page.")
        #expect(SharedContent(link: page, contentText: "See https://example.com/page").postText(note: "")
            == "See https://example.com/page")
    }

    @Test func aLongerLinkInTheTextIsAnotherLink() {
        #expect(SharedContent(text: "See https://example.com/page2", link: page).postText(note: "")
            == "See https://example.com/page2\n\nhttps://example.com/page")
    }

    /// Some apps share a link twice, once as text. The title still belongs above it.
    @Test func aLinkSharedAsTextTooKeepsItsTitleAboveIt() {
        #expect(SharedContent(text: "https://example.com/page", link: page, contentText: "A page").postText(note: "")
            == "A page\nhttps://example.com/page")
    }

    /// The link stays where the text has it, so the title goes above the text, never below the link.
    @Test func theTitleOfALinkInsideTheTextGoesAboveTheText() {
        #expect(SharedContent(text: "See https://example.com/page", link: page, contentText: "A page").postText(note: "Why")
            == "Why\n\nA page\nSee https://example.com/page")
    }

    /// The same passage with its lines broken elsewhere is not a title.
    @Test func aTitleThatRepeatsTheTextWithOtherSpacingIsLeftOut() {
        #expect(SharedContent(text: "One.\nTwo.", link: page, contentText: "One. Two.").postText(note: "")
            == "One.\nTwo.\n\nhttps://example.com/page")
    }

    /// An app may put the passage only in the share's own text, with no attachment for it.
    @Test func textThatCameWithoutAnAttachmentIsKept() {
        #expect(SharedContent(contentText: "A passage.").postText(note: "Why") == "Why\n\nA passage.")
        #expect(SharedContent(text: "A passage.", contentText: "From an app").postText(note: "") == "A passage.")
    }

    // MARK: whether it can be posted

    /// A share that couldn't be read must not look saved because a note went through.
    @Test func aNoteAloneNeverPosts() throws {
        let store = try TestStore()
        let shared = SharedContent(photosOffered: 2, photosFailed: 2)
        #expect(!shared.canPost)
        #expect(try !shared.save(note: "My note", now: now, in: store.container))
        #expect(try store.context.fetch(FetchDescriptor<Post>()).isEmpty)
    }

    @Test func oneReadablePartIsEnoughToPost() throws {
        #expect(SharedContent(photos: try ComposerPhotosTests.make(1), photosOffered: 3, photosFailed: 2).canPost)
        #expect(SharedContent(text: "A passage.").canPost)
        #expect(SharedContent(link: page).canPost)
        #expect(!SharedContent(text: " \n").canPost)
    }

    // MARK: saving

    @Test func savingMakesOnePostOfTheNoteAndEverythingShared() throws {
        let store = try TestStore()
        let first = try #require(PreparedPhoto(imageData: try TestImages.png(width: 10, height: 20)))
        let second = try #require(PreparedPhoto(imageData: try TestImages.png(width: 30, height: 20)))
        let shared = SharedContent(photos: [first, second], photosOffered: 2, link: page, contentText: "A page")
        #expect(try shared.save(note: "Why", now: now, in: store.container))
        let posts = try store.context.fetch(FetchDescriptor<Post>())
        #expect(posts.map(\.text) == ["Why\n\nA page\nhttps://example.com/page"])
        #expect(posts.first?.photos.map(\.pixelWidth) == [10, 30])
        #expect(posts.first?.createdAt == now)
        #expect(posts.first?.kind == .untyped)
    }

    /// The person taps Post again after a failed save. The failed attempt must not come back as a second post.
    @Test func savingAgainAfterAFailureMakesOnePost() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SharedContentTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = root.appending(path: "InnerFeed.store")
        let container = try InnerFeedStore.container(at: store)
        let shared = SharedContent(text: "A passage")

        // Taking the table away makes SQLite refuse the save with an ordinary error, as a full disk does.
        try run("ALTER TABLE ZPOST RENAME TO ZAWAY", on: store)
        #expect(throws: (any Error).self) { try shared.save(note: "Why", now: now, in: container) }

        try run("ALTER TABLE ZAWAY RENAME TO ZPOST", on: store)
        #expect(try shared.save(note: "Why", now: now, in: container))
        #expect(try ModelContext(container).fetch(FetchDescriptor<Post>()).map(\.text) == ["Why\n\nA passage"])
    }

    /// SwiftData saves what is pending in its contexts when the app or the sheet goes away. A share that said
    /// it failed must not turn up later.
    @Test @MainActor func aFailedSaveIsNotSavedWhenTheSheetCloses() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "SharedContentTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = root.appending(path: "InnerFeed.store")
        let container = try InnerFeedStore.container(at: store)
        try run("ALTER TABLE ZPOST RENAME TO ZAWAY", on: store)
        #expect(throws: (any Error).self) {
            try SharedContent(text: "A passage").save(note: "Why", now: now, in: container)
        }
        try run("ALTER TABLE ZAWAY RENAME TO ZPOST", on: store)

        NotificationCenter.default.post(name: Self.goingAway, object: nil)

        #expect(try ModelContext(container).fetchCount(FetchDescriptor<Post>()) == 0)
    }

    #if canImport(UIKit)
    private static let goingAway = UIApplication.willResignActiveNotification
    #else
    private static let goingAway = NSApplication.willResignActiveNotification
    #endif

    private func run(_ sql: String, on store: URL) throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        try #require(sqlite3_open(store.path, &database) == SQLITE_OK)
        try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
    }

    // MARK: what the sheet says

    /// The photo message for a share of this many photos, where this many of the first four couldn't be read.
    func photoMessage(offered: Int, failed: Int) throws -> String? {
        let read = try ComposerPhotosTests.make(min(offered, 4) - failed)
        return SharedContent(photos: read, photosOffered: offered, photosFailed: failed).photoMessage.map { String($0.characters) }
    }

    @Test func photosThatAllFitNeedNoMessage() throws {
        #expect(try photoMessage(offered: 4, failed: 0) == nil)
        #expect(SharedContent(text: "A passage.").photoMessage == nil)
    }

    @Test func moreThanFourPhotosSaysWhichAreSaved() throws {
        #expect(try photoMessage(offered: 6, failed: 0) == "Only 4 photos per post. The first 4 of 6 will be saved.")
    }

    @Test func unreadablePhotosSayHowManyAreLeft() throws {
        #expect(try photoMessage(offered: 4, failed: 1) == "Couldn't add 1 photo. The other 3 will be saved.")
        #expect(try photoMessage(offered: 4, failed: 2) == "Couldn't add 2 photos. The other 2 will be saved.")
    }

    @Test func unreadablePhotosAmongTooManySayBoth() throws {
        #expect(try photoMessage(offered: 6, failed: 1)
            == "Only 4 photos per post. Couldn't add 1 of the first 4, so 3 will be saved.")
    }

    /// Shared with text or a link that can still be posted.
    @Test func whenNoPhotoCouldBeReadNoneIsPromised() throws {
        #expect(try photoMessage(offered: 1, failed: 1) == "Couldn't add 1 photo.")
        #expect(try photoMessage(offered: 6, failed: 4) == "Couldn't add 6 photos.")
    }

    /// Text or a link that couldn't be read is named before Post is tapped, like a photo.
    @Test func textOrALinkThatCannotBeReadIsNamed() throws {
        func message(_ content: SharedContent) -> String? { content.message.map { String($0.characters) } }
        #expect(message(SharedContent(textFailed: true, link: page)) == "Couldn't add the text.")
        #expect(message(SharedContent(text: "A passage.", textFailed: true)) == "Couldn't add some of the text.")
        #expect(message(SharedContent(linkFailed: true, contentText: "A page")) == "Couldn't add the link.")
        let photos = try ComposerPhotosTests.make(3)
        #expect(message(SharedContent(photos: photos, photosOffered: 4, photosFailed: 1, textFailed: true))
            == "Couldn't add 1 photo. The other 3 will be saved. Couldn't add the text.")
        #expect(message(SharedContent(text: "A passage.", link: page)) == nil)
    }

    /// The share's own text stands in for the attachment that couldn't be read, so nothing is missing.
    @Test func theSharesOwnTextReplacesUnreadableText() {
        let shared = SharedContent(textFailed: true, contentText: "A passage.")
        #expect(shared.text == "A passage.")
        #expect(shared.message == nil)
    }

    @Test func eachFailureSaysThatNothingWasSaved() {
        func text(_ message: AttributedString) -> String { String(message.characters) }
        #expect(text(SharedContent.nothingReadable) == "Couldn't read what you shared. Nothing was saved.")
        #expect(text(SharedContent.saveFailed) == "Couldn't save the post. Tap Post to try again.")
        #expect(text(SharedContent.message(forOpenError: InnerFeedStore.ExtensionOpenError.storeNotInGroupYet))
            == "Open Inner Feed once, then share again.")
        #expect(text(SharedContent.message(forOpenError: InnerFeedStore.ExtensionOpenError.noAppGroup))
            == "Inner Feed can't save right now. Nothing was saved.")
        #expect(text(SharedContent.message(forOpenError: CocoaError(.fileReadCorruptFile)))
            == "Inner Feed can't save right now. Nothing was saved.")
    }
}
