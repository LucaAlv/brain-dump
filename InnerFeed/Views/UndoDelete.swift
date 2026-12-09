import SwiftData
import SwiftUI

/// Runs a delete with its undo window: hides the post now, deletes it for real once the window
/// has passed, and lets the latest delete be undone until then.
///
/// Holds ids, not posts: another device may delete a post meanwhile, and its model with it.
@Observable
final class UndoDelete {
    /// The post whose delete can be undone now.
    private(set) var pending: UUID?
    /// The posts this window asked to delete and hasn't deleted yet. Only this window deletes them early;
    /// other devices wait until the request is abandoned (`Post.sweepDeletions`).
    private var requested: [UUID] = []
    private var timer: Task<Void, Never>?

    func delete(_ post: Post, in context: ModelContext) {
        try? post.requestDeletion(now: .now, in: context)
        requested.append(post.id)
        pending = post.id
        restartTimer(in: context)
    }

    func undo(in context: ModelContext) {
        guard let id = pending else { return }
        timer?.cancel()
        pending = nil
        requested.removeAll { $0 == id }
        _ = try? Post.undoDeletion(of: id, in: context)
        if !requested.isEmpty { restartTimer(in: context) }
    }

    /// One timer for every delete: a second delete inside the window restarts it, and when it fires it
    /// finishes both, along with requests other devices abandoned.
    private func restartTimer(in context: ModelContext) {
        timer?.cancel()
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Post.undoWindow))
            guard !Task.isCancelled, let self else { return }
            if let stillUndoable = try? Post.finishDeletions(of: requested, now: .now, in: context) {
                requested = stillUndoable
            }
            try? Post.sweepDeletions(now: .now, in: context)
            pending = nil
        }
    }
}
