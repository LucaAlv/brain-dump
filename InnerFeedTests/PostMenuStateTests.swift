import Testing

/// Which Post menu commands the Mac offers (`PostMenuState`).
@Suite("Post menu state")
struct PostMenuStateTests {
    @Test func aSelectedPostCanBeActedOnAndDeleted() {
        let state = PostMenuState(hasSelection: true, isComposing: false, isEditingText: false)
        #expect(state.canAct)
        #expect(state.canDelete)
    }

    @Test func noSelectionTurnsEverythingOff() {
        let state = PostMenuState(hasSelection: false, isComposing: false, isEditingText: false)
        #expect(!state.canAct)
        #expect(!state.canDelete)
    }

    /// So ⌘1 or ⌘D never changes the post behind the composer.
    @Test func composingTurnsEverythingOff() {
        let state = PostMenuState(hasSelection: true, isComposing: true, isEditingText: false)
        #expect(!state.canAct)
        #expect(!state.canDelete)
    }

    /// ⌘⌫ in a text field deletes to the start of the line, not the post.
    @Test func editingTextTurnsOnlyDeleteOff() {
        let state = PostMenuState(hasSelection: true, isComposing: false, isEditingText: true)
        #expect(state.canAct)
        #expect(!state.canDelete)
    }
}
