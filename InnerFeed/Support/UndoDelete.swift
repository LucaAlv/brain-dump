import Foundation
import Observation
import SwiftData

/// Runs a window's deletes (`DeleteRequests`) on a timer: hides the post now, deletes it for real once the
/// undo window has passed, and lets the latest delete be undone until then.
///
/// On the Mac the delete also goes on the window's `UndoManager` as "Delete Post", so Edit ▸ Undo and ⌘Z
/// undo it. Only the latest delete can be undone, so there is one such action at a time, removed once the
/// capsule's Undo or the timer has dealt with the delete, and an undo registers no redo.
@Observable
final class UndoDelete {
    private var requests: DeleteRequests
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private weak var undoManager: UndoManager?
    /// Called with the restored post's id after an undo, from the capsule or the Undo menu.
    @ObservationIgnored var onRestore: (UUID) -> Void = { _ in }

    init(install: String = InstallID.current) {
        requests = DeleteRequests(install: install)
    }

    /// The post whose delete can be undone now.
    var pending: UUID? { requests.undoable }

    func delete(_ post: Post, in context: ModelContext, undoManager: UndoManager? = nil) {
        removeUndoAction()
        do {
            try requests.delete(post, now: .now, in: context)
        } catch {
            AppLog.failure(AppLog.save, "deletePost", reason: "saveFailed", error: error)
        }
        if let undoManager {
            self.undoManager = undoManager
            undoManager.registerUndo(withTarget: self) { target in
                // The action is already off the stack; registering nothing here leaves no redo.
                target.restore(in: context)
            }
            undoManager.setActionName("Delete Post")
        }
        restartTimer(in: context)
    }

    /// The capsule's Undo.
    func undo(in context: ModelContext) {
        removeUndoAction()
        restore(in: context)
    }

    /// Deletes what has waited out its undo window. The timer calls it.
    func finish(now: Date, in context: ModelContext) {
        removeUndoAction()
        do {
            try requests.finish(now: now, in: context)
        } catch {
            AppLog.failure(AppLog.save, "finishDeletes", reason: "saveFailed", error: error)
        }
    }

    private func restore(in context: ModelContext) {
        timer?.cancel()
        let restored: UUID?
        do {
            restored = try requests.undo(in: context)
        } catch {
            AppLog.failure(AppLog.save, "undoDelete", reason: "saveFailed", error: error)
            restored = nil
        }
        if requests.isWaiting { restartTimer(in: context) }
        if let restored { onRestore(restored) }
    }

    private func removeUndoAction() {
        undoManager?.removeAllActions(withTarget: self)
    }

    /// One timer for every delete: a second delete inside the window restarts it, and when it fires it
    /// finishes both. It holds on to this object until then, so closing the window inside the undo window
    /// still finishes its deletes.
    private func restartTimer(in context: ModelContext) {
        timer?.cancel()
        timer = Task { [self] in
            try? await Task.sleep(for: .seconds(Post.undoWindow))
            guard !Task.isCancelled else { return }
            finish(now: .now, in: context)
            if requests.isWaiting { restartTimer(in: context) }
        }
    }
}
