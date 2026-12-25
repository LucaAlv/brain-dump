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

    /// So ⌘⌫ never deletes the post behind the sheet.
    @Test func unfinishedDeletesTurnsEverythingOff() {
        let state = PostMenuState(
            hasSelection: true, isComposing: false, isEditingText: false,
            isShowingUnfinishedDeletes: true, hasUnfinishedDeletes: true
        )
        #expect(!state.canAct)
        #expect(!state.canDelete)
    }

    @Test(arguments: [
        (waiting: true, composing: false, showing: false, on: true),
        (waiting: false, composing: false, showing: false, on: false),
        (waiting: true, composing: true, showing: false, on: false),
        (waiting: true, composing: false, showing: true, on: false),
    ])
    func unfinishedDeletesOpensOnlyWhenAPostWaitsAndNoSheetIsUp(
        _ example: (waiting: Bool, composing: Bool, showing: Bool, on: Bool)
    ) {
        let state = PostMenuState(
            hasSelection: false, isComposing: example.composing, isEditingText: false,
            isShowingUnfinishedDeletes: example.showing, hasUnfinishedDeletes: example.waiting
        )
        #expect(state.canOpenUnfinishedDeletes == example.on)
    }
}
