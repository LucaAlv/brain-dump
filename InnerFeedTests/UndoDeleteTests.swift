import Foundation
import SwiftData
import Testing

/// A window's deletes on the Mac's Edit ▸ Undo (`UndoDelete` with an `UndoManager`): one "Delete Post" at a
/// time, gone once the capsule's Undo or the timer has dealt with the delete, and never a redo.
@Suite("Undo delete")
struct UndoDeleteTests {
    let store: TestStore
    let undoManager = UndoManager()
    let undoDelete = UndoDelete(install: "Mac install")

    init() throws { store = try TestStore() }

    /// One user action, such as a click on Delete. An `UndoManager` that groups by event opens a group when
    /// something registers an undo, and the run loop closes it once the event is handled; one turn of the
    /// main run loop does that here.
    func event(_ action: () throws -> Void) rethrows {
        try action()
        RunLoop.main.run(until: .now)
        #expect(undoManager.groupingLevel == 0)
    }

    var context: ModelContext { store.context }

    func post(_ text: String) throws -> Post {
        try #require(try Post.create(text: text, now: .now, in: context))
    }

    func visibleTexts() throws -> [String] {
        try context.fetch(Post.visibleDescriptor).map(\.text)
    }

    @Test func aDeleteRegistersOneDeletePostAction() throws {
        try event { undoDelete.delete(try post("Oops"), in: context, undoManager: undoManager) }
        #expect(undoManager.canUndo)
        #expect(undoManager.undoActionName == "Delete Post")
    }

    @Test func undoingThroughTheUndoManagerRestoresThePostAndReportsIt() throws {
        let oops = try post("Oops")
        var restored: [UUID] = []
        undoDelete.onRestore = { restored.append($0) }
        event { undoDelete.delete(oops, in: context, undoManager: undoManager) }

        undoManager.undo()
        #expect(try visibleTexts() == ["Oops"])
        #expect(restored == [oops.id])
        #expect(!undoManager.canRedo)
        #expect(!undoManager.canUndo)
    }

    /// Only the latest delete can be undone, so a second delete replaces the first's action.
    @Test func aSecondDeleteReplacesTheFirstAction() throws {
        let first = try post("First")
        let second = try post("Second")
        event { undoDelete.delete(first, in: context, undoManager: undoManager) }
        event { undoDelete.delete(second, in: context, undoManager: undoManager) }

        undoManager.undo()
        #expect(try visibleTexts() == ["Second"])
        #expect(!undoManager.canUndo)
    }

    @Test func theCapsulesUndoRemovesTheAction() throws {
        let oops = try post("Oops")
        var restored: [UUID] = []
        undoDelete.onRestore = { restored.append($0) }
        event { undoDelete.delete(oops, in: context, undoManager: undoManager) }

        event { undoDelete.undo(in: context) }
        #expect(restored == [oops.id])
        #expect(!undoManager.canUndo)
    }

    @Test func finishingRemovesTheAction() throws {
        try event { undoDelete.delete(try post("Oops"), in: context, undoManager: undoManager) }

        event { undoDelete.finish(now: .now + Post.undoWindow, in: context) }
        #expect(!undoManager.canUndo)
        #expect(try context.fetch(FetchDescriptor<Post>()).isEmpty)
    }

    /// Another device deleted it meanwhile: nothing to select.
    @Test func anUndoThatRestoresNothingReportsNothing() throws {
        let oops = try post("Oops")
        var restored: [UUID] = []
        undoDelete.onRestore = { restored.append($0) }
        event { undoDelete.delete(oops, in: context, undoManager: undoManager) }
        context.delete(oops)
        try context.save()

        undoManager.undo()
        #expect(restored.isEmpty)
    }

    // Value: protects=iPhone's capsule delete/undo with no UndoManager; fails_when=the Support move or undo-manager code breaks the nil-manager path; why_new=every test here passes an UndoManager; seam=none; no_claim=the 5 s timer
    /// The iPhone has no Edit menu: the delete waits for the capsule's Undo, which brings it back.
    @Test func withoutAnUndoManagerTheCapsuleStillUndoes() throws {
        let oops = try post("Oops")
        var restored: [UUID] = []
        undoDelete.onRestore = { restored.append($0) }
        undoDelete.delete(oops, in: context)
        #expect(undoDelete.pending == oops.id)
        #expect(try visibleTexts().isEmpty)

        undoDelete.undo(in: context)
        #expect(undoDelete.pending == nil)
        #expect(try visibleTexts() == ["Oops"])
        #expect(restored == [oops.id])
    }
}
