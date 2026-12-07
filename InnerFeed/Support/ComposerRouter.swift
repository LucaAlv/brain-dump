import Foundation
import Observation

/// Whether the composer is up, and the way to raise it from outside the timeline.
/// The timeline's sheet binds to `isComposing`; the open-composer intent and the compose URL call in here.
@Observable final class ComposerRouter {
    /// The app's router. The open-composer intent uses it directly, so it needs no registration.
    static let shared = ComposerRouter()
    /// Opens the app with the composer up. The lock-screen widget can use it as its link.
    static let composeURL = URL(string: "innerfeed://compose")!

    /// Whether the composer sheet is up. The sheet's binding sets it back to false on dismissal.
    var isComposing = false
    /// Counts compose requests, so an open composer can bring the keyboard back on a repeat request.
    private(set) var requests = 0

    func openComposer() {
        isComposing = true
        requests += 1
    }

    /// Opens the composer for the compose URL. Returns false, changing nothing, for any other URL.
    @discardableResult func handle(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == Self.composeURL.scheme, url.host() == Self.composeURL.host()
        else { return false }
        openComposer()
        return true
    }
}
