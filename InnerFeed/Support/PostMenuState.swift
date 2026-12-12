/// Which Post menu commands are on for the front window.
struct PostMenuState {
    let hasSelection: Bool
    let isComposing: Bool
    let isEditingText: Bool

    /// Edit Text, Type and Star.
    var canAct: Bool { hasSelection && !isComposing }
    var canDelete: Bool { canAct && !isEditingText }
}
