/// Which sheet the Mac window shows, and what closing one does. The composer always wins over Unfinished
/// Deletes. Whether the composer is wanted is `ComposerRouter`'s to say, so it comes in as `isComposing`.
struct MacSheet {
    enum Sheet: Identifiable {
        case composer, unfinishedDeletes
        var id: Self { self }
    }

    private var wantsUnfinishedDeletes = false
    /// The sheet on screen, from when its content appears until it has closed.
    private var onScreen: Sheet?

    /// The sheet to show now. None while one that is no longer wanted is still on screen: it closes first.
    /// Given the next sheet at once, the Mac swaps the content in place, and the composer then gets no
    /// keyboard and can't be closed.
    func shown(isComposing: Bool) -> Sheet? {
        let wanted = wanted(isComposing: isComposing)
        return onScreen == nil || onScreen == wanted ? wanted : nil
    }

    private func wanted(isComposing: Bool) -> Sheet? {
        if isComposing { return .composer }
        return wantsUnfinishedDeletes ? .unfinishedDeletes : nil
    }

    mutating func openUnfinishedDeletes() { wantsUnfinishedDeletes = true }

    /// Gives up Unfinished Deletes, so it doesn't come back when the composer closes, nor in the moment
    /// `ComposerRouter` lowers its flag to retry a composer that missed its presentation.
    mutating func composerRequested() { wantsUnfinishedDeletes = false }

    mutating func appeared(_ sheet: Sheet) { onScreen = sheet }

    /// The person closed a sheet. SwiftUI doesn't say which, and a replaced sheet can report it after the
    /// composer was asked for, so it counts for the one on screen. Returns that sheet; the caller tells the
    /// router about the composer.
    mutating func dismissed(isComposing: Bool) -> Sheet? {
        let sheet = onScreen ?? wanted(isComposing: isComposing)
        if sheet == .unfinishedDeletes { wantsUnfinishedDeletes = false }
        return sheet
    }

    /// The sheet that was on screen is gone, whoever closed it. A wanted one can open now.
    mutating func closed() { onScreen = nil }

    /// Whether the timeline's list takes the keyboard now that a sheet has closed.
    func listGetsKeyboard(isComposing: Bool) -> Bool { wanted(isComposing: isComposing) == nil }
}
