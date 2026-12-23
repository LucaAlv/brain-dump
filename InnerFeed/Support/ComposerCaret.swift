/// Decides when the Mac composer moves the caret to the end of the draft. AppKit selects a text field's
/// whole text when the field gains focus, so without this the first key typed would replace a kept draft.
/// Only focus the composer asked for moves the caret: a click into the text keeps the spot it landed on.
struct ComposerCaret {
    /// The next focus is the composer's own. True from the start, since AppKit may focus the field first.
    private var isDue = true

    /// The composer is about to focus its text field.
    mutating func focusRequested(alreadyFocused: Bool) {
        if !alreadyFocused { isDue = true }
    }

    /// The text field gained or lost focus. Returns true when the caret should go to the end of the text.
    mutating func focusChanged(to focused: Bool) -> Bool {
        guard focused, isDue else { return false }
        isDue = false
        return true
    }
}
