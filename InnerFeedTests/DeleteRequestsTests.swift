import Foundation
import SwiftData
import Testing

/// One window's deletes (`DeleteRequests`): the latest can be undone, and each is finished once its undo
/// window has passed.
@Suite("Delete requests")
struct DeleteRequestsTests {
    let store: TestStore
    let now = Date(timeIntervalSince1970: 1_795_000_000)
    var requests = DeleteRequests(install: "iPhone install")

    init() throws { store = try TestStore() }

    var context: ModelContext { store.context }

    func post(_ text: String) throws -> Post {
        try #require(try Post.create(text: text, now: now, in: context))
    }

    /// Every post in the store, hidden or not, by text.
    func allTexts() throws -> [String] {
        try context.fetch(FetchDescriptor<Post>(sortBy: [SortDescriptor(\.text)])).map(\.text)
    }

    func visibleTexts() throws -> [String] {
        try context.fetch(Post.visibleDescriptor).map(\.text)
    }

    @Test mutating func aDeleteHidesThePostAndCanBeUndone() throws {
        let oops = try post("Oops")
        try requests.delete(oops, now: now, in: context)
        #expect(requests.undoable == oops.id)
        #expect(try visibleTexts().isEmpty)

        try requests.undo(in: context)
        #expect(requests.undoable == nil)
        #expect(try visibleTexts() == ["Oops"])
        #expect(!requests.isWaiting)
    }

    /// Delete A, delete B, undo B: A is still deleted when the window's timer fires.
    @Test mutating func undoingTheLatestDeleteStillFinishesTheEarlierOne() throws {
        let first = try post("First")
        let second = try post("Second")
        try requests.delete(first, now: now, in: context)
        try requests.delete(second, now: now + 2, in: context)
        try requests.undo(in: context)
        #expect(requests.isWaiting)

        try requests.finish(now: now + 7, in: context)
        #expect(try allTexts() == ["Second"])
        #expect(!requests.isWaiting)
    }

    /// The timer fires 5 s after the latest delete, and both go.
    @Test mutating func finishingDeletesEveryPostWhoseUndoWindowHasPassed() throws {
        try requests.delete(try post("First"), now: now, in: context)
        try requests.delete(try post("Second"), now: now + 2, in: context)

        try requests.finish(now: now + 7, in: context)
        #expect(try allTexts().isEmpty)
        #expect(requests.undoable == nil)
        #expect(!requests.isWaiting)
    }

    /// A delete still inside its window (a clock that stepped back) waits for the next finish.
    @Test mutating func finishingKeepsADeleteStillInsideItsWindow() throws {
        try requests.delete(try post("Oops"), now: now, in: context)
        try requests.finish(now: now + 4, in: context)
        #expect(try allTexts() == ["Oops"])
        #expect(requests.isWaiting)
        try requests.finish(now: now + 5, in: context)
        #expect(try allTexts().isEmpty)
    }

    /// Finishing also sweeps what this install left behind, such as a delete made just before another of
    /// its windows closed.
    @Test mutating func finishingSweepsThisInstallsOtherRequests() throws {
        let leftOver = try post("Left by a closed window")
        try leftOver.requestDeletion(now: now, by: "iPhone install", in: context)
        try requests.delete(try post("Oops"), now: now + 1, in: context)

        try requests.finish(now: now + 6, in: context)
        #expect(try allTexts().isEmpty)
    }

    @Test mutating func undoReturnsTheRestoredPost() throws {
        let oops = try post("Oops")
        try requests.delete(oops, now: now, in: context)
        #expect(try requests.undo(in: context) == oops.id)
        #expect(try requests.undo(in: context) == nil)
    }

    /// Another device's sweep deleted it meanwhile: nothing comes back, and the timeline selects nothing.
    @Test mutating func undoReturnsNilWhenThePostWasDeletedMeanwhile() throws {
        let oops = try post("Oops")
        try requests.delete(oops, now: now, in: context)
        context.delete(oops)
        try context.save()
        #expect(try requests.undo(in: context) == nil)
    }
}
