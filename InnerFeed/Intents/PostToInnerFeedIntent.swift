import AppIntents
import SwiftData

/// Saves text as a new post without opening the app, for Siri and Shortcuts.
struct PostToInnerFeedIntent: AppIntent {
    static let title: LocalizedStringResource = "Post to Inner Feed"
    static let description = IntentDescription("Saves text as a new post without opening Inner Feed.")
    static let supportedModes: IntentModes = .background

    @Parameter(title: "Text", requestValueDialog: "What's on your mind?")
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        // Siri can run this before any window has opened, so it may be the one that starts the load.
        let container = try await InnerFeedStore.loading.value
        let post = try Post.create(text: text, now: .now, in: container.mainContext)
        return .result(dialog: post == nil ? "Nothing to post." : "Posted.")
    }
}
