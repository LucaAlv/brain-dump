import SwiftData
import SwiftUI

/// Runs a delete with its undo window: hides the post now, deletes it for real once the window
/// has passed, and lets the latest delete be undone until then.
@Observable
final class UndoDelete {
    private(set) var pending: Post?
    private var sweep: Task<Void, Never>?

    func delete(_ post: Post, in context: ModelContext) {
        try? post.requestDeletion(now: .now, in: context)
        pending = post
        sweep?.cancel()
        sweep = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Post.undoWindow))
            guard !Task.isCancelled else { return }
            try? Post.sweepDeletions(now: .now, in: context)
            self?.pending = nil
        }
    }

    func undo(in context: ModelContext) {
        guard let post = pending else { return }
        sweep?.cancel()
        try? post.undoDeletion(in: context)
        pending = nil
    }
}
