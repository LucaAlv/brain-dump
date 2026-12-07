import AppIntents

/// The App Shortcuts Siri and the Shortcuts app offer without any setup.
/// Phrases can't carry free-form text, so Siri asks for the post's text after the phrase.
nonisolated struct InnerFeedShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PostToInnerFeedIntent(),
            phrases: ["Post to \(.applicationName)", "Add a post to \(.applicationName)"],
            shortTitle: "Post to Inner Feed",
            systemImageName: "square.and.pencil"
        )
        AppShortcut(
            intent: OpenComposerIntent(),
            phrases: ["New post in \(.applicationName)", "Open the \(.applicationName) composer"],
            shortTitle: "New Post",
            systemImageName: "plus.bubble"
        )
    }
}
