import Foundation
import SwiftData

/// The deletes one window asked for and hasn't finished, and the latest, which it can still undo. The
/// window's timer finishes them (`UndoDelete`).
///
/// Holds ids, not posts: another device may delete a post meanwhile, and its model with it.
struct DeleteRequests {
    /// This install of the app, named in each request so only it deletes the post early.
    let install: String
    /// The post whose delete can be undone now.
    private(set) var undoable: UUID?
    /// The posts this window asked to delete and hasn't deleted yet.
    private var waiting: [UUID] = []

    init(install: String) { self.install = install }

    /// Whether a delete is still waiting for its undo window to pass.
    var isWaiting: Bool { !waiting.isEmpty }

    /// Hides the post until it's finished or undone. Queued before the request is saved, so a delete whose
    /// save fails can still be undone, and is finished like any other.
    mutating func delete(_ post: Post, now: Date, in context: ModelContext) throws {
        waiting.append(post.id)
        undoable = post.id
        try post.requestDeletion(now: now, by: install, in: context)
    }

    /// Shows the latest deleted post again, if it's still waiting. The earlier deletes still finish.
    mutating func undo(in context: ModelContext) throws {
        guard let id = undoable else { return }
        undoable = nil
        waiting.removeAll { $0 == id }
        try Post.undoDeletion(of: id, in: context)
    }

    /// Deletes the posts whose undo window has passed, and sweeps what this install left behind and other
    /// devices' requests old enough to be abandoned. A delete still inside its window keeps waiting.
    mutating func finish(now: Date, in context: ModelContext) throws {
        undoable = nil
        waiting = try Post.finishDeletions(of: waiting, now: now, in: context)
        try Post.sweepDeletions(now: now, install: install, in: context)
    }
}
