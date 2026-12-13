import Foundation
import Observation

/// Which window has the composer up, and the way to raise it from outside the timeline.
/// Each window's timeline has its own id and binds its sheet to `isComposing(in:)`, so a request
/// opens the composer in one window only. The open-composer intent, which knows no window, goes to
/// the active one, or waits for the first window when the app is still launching.
@Observable final class ComposerRouter {
    /// The app's router. The open-composer intent uses it directly, so it needs no registration.
    static let shared = ComposerRouter()
    /// Opens the app with the composer up. The lock-screen widget can use it as its link.
    static let composeURL = URL(string: "innerfeed://compose")!

    /// One compose request. A new one while the composer is showing brings the keyboard back.
    struct Request: Equatable {
        let window: UUID
        let serial: Int
    }

    /// The window whose sheet should be up.
    private var composingWindow: UUID?
    /// The window whose composer is actually on screen, as the composer reports it.
    private var shownWindow: UUID?
    /// The window that gets requests that name none.
    private var activeWindow: UUID?
    /// A request that named no window, made before any window was active.
    private var waitingForWindow = false
    /// A window to raise the composer in again once its sheet has seen the flag go false.
    private var retryWindow: UUID?
    private(set) var lastRequest: Request?

    func isComposing(in window: UUID) -> Bool { composingWindow == window }

    /// Opens the composer in `window`, or in the active window when it is nil.
    func openComposer(in window: UUID? = nil) {
        guard let window = window ?? activeWindow else {
            waitingForWindow = true
            return
        }
        lastRequest = Request(window: window, serial: (lastRequest?.serial ?? 0) + 1)
        if composingWindow == window, shownWindow != window {
            // The sheet missed its presentation: setting the flag to true again would change
            // nothing, so drop it and raise it again after the sheet has seen it go false.
            composingWindow = nil
            retryWindow = window
        } else {
            composingWindow = window
        }
    }

    /// Finishes a retried open. The timeline calls it after any change to the composing window.
    func retryPendingOpen() {
        guard let window = retryWindow, composingWindow == nil else { return }
        retryWindow = nil
        composingWindow = window
    }

    /// Opens the composer for the compose URL. Returns false, changing nothing, for any other URL.
    @discardableResult func handle(_ url: URL, in window: UUID) -> Bool {
        guard url.scheme?.lowercased() == Self.composeURL.scheme, url.host()?.lowercased() == Self.composeURL.host(),
              url.path().isEmpty, url.port == nil, url.user() == nil
        else { return false }
        openComposer(in: window)
        return true
    }

    /// The sheet in `window` was dismissed by the person.
    func composerDismissed(in window: UUID) {
        if composingWindow == window { composingWindow = nil }
    }

    func composerAppeared(in window: UUID) { shownWindow = window }

    func composerDisappeared(in window: UUID) {
        if shownWindow == window { shownWindow = nil }
    }

    func windowBecameActive(_ window: UUID) {
        activeWindow = window
        if waitingForWindow {
            waitingForWindow = false
            openComposer(in: window)
        }
    }

    func windowClosed(_ window: UUID) {
        if activeWindow == window { activeWindow = nil }
        if composingWindow == window { composingWindow = nil }
        if retryWindow == window { retryWindow = nil }
        composerDisappeared(in: window)
    }
}
