import AppIntents

/// The one place the open-composer intent can open. `OpenIntent` needs a target, so this is it.
nonisolated enum ComposeDestination: String, AppEnum {
    case composer

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Screen"
    static let caseDisplayRepresentations: [ComposeDestination: DisplayRepresentation] = [.composer: "Composer"]
}

/// Opens Inner Feed with the composer up and the keyboard showing.
/// The lock-screen widget, Control Center control and Action Button use it, so it references only
/// `ComposerRouter` and can compile into the widget extension too.
struct OpenComposerIntent: OpenIntent {
    static let title: LocalizedStringResource = "New Post"
    static let description = IntentDescription("Opens Inner Feed ready to type a new post.")

    @Parameter(title: "Screen", default: .composer)
    var target: ComposeDestination

    @MainActor
    func perform() async throws -> some IntentResult {
        ComposerRouter.shared.openComposer()
        return .result()
    }
}
