import Testing

@Suite("Composer caret")
struct ComposerCaretTests {
    @Test func openingTheComposerPutsTheCaretAtTheEnd() {
        var caret = ComposerCaret()
        caret.focusRequested(alreadyFocused: false)
        let moves = caret.focusChanged(to: true)
        #expect(moves)
    }

    /// AppKit may focus the sheet's first field itself, before the composer asks.
    @Test func focusThatArrivesBeforeTheComposerAsksStillPutsTheCaretAtTheEnd() {
        var caret = ComposerCaret()
        let moves = caret.focusChanged(to: true)
        #expect(moves)
    }

    @Test func clickingBackIntoTheTextLeavesTheCaretWhereItLanded() {
        var caret = ComposerCaret()
        caret.focusRequested(alreadyFocused: false)
        _ = caret.focusChanged(to: true)
        _ = caret.focusChanged(to: false)
        let moves = caret.focusChanged(to: true)
        #expect(!moves)
    }

    @Test func aRequestAfterTheTextLostFocusPutsTheCaretAtTheEndAgain() {
        var caret = ComposerCaret()
        _ = caret.focusChanged(to: true)
        _ = caret.focusChanged(to: false)
        caret.focusRequested(alreadyFocused: false)
        let moves = caret.focusChanged(to: true)
        #expect(moves)
    }

    /// Nothing changes focus then, so the request must not be saved up for a later click.
    @Test func aRequestWhileTypingLeavesTheCaretAloneNowAndOnTheNextClick() {
        var caret = ComposerCaret()
        _ = caret.focusChanged(to: true)
        caret.focusRequested(alreadyFocused: true)
        _ = caret.focusChanged(to: false)
        let moves = caret.focusChanged(to: true)
        #expect(!moves)
    }
}
