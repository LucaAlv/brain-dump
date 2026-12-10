import SwiftData
import SwiftUI

/// Runs a window's deletes (`DeleteRequests`) on a timer: hides the post now, deletes it for real once the
/// undo window has passed, and lets the latest delete be undone until then.
@Observable
final class UndoDelete {
    private var requests = DeleteRequests(install: InstallID.current)
    private var timer: Task<Void, Never>?

    /// The post whose delete can be undone now.
    var pending: UUID? { requests.undoable }

    func delete(_ post: Post, in context: ModelContext) {
        try? requests.delete(post, now: .now, in: context)
        restartTimer(in: context)
    }

    func undo(in context: ModelContext) {
        timer?.cancel()
        try? requests.undo(in: context)
        if requests.isWaiting { restartTimer(in: context) }
    }

    /// One timer for every delete: a second delete inside the window restarts it, and when it fires it
    /// finishes both. It holds on to this object until then, so closing the window inside the undo window
    /// still finishes its deletes.
    private func restartTimer(in context: ModelContext) {
        timer?.cancel()
        timer = Task { [self] in
            try? await Task.sleep(for: .seconds(Post.undoWindow))
            guard !Task.isCancelled else { return }
            try? requests.finish(now: .now, in: context)
            if requests.isWaiting { restartTimer(in: context) }
        }
    }
}
