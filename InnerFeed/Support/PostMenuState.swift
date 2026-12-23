/// Which Post menu commands are on for the front window.
struct PostMenuState {
    let hasSelection: Bool
    let isComposing: Bool
    let isEditingText: Bool
    /// The window's Unfinished Deletes sheet is up.
    var isShowingUnfinishedDeletes = false
    /// A post is waiting in Unfinished Deletes.
    var hasUnfinishedDeletes = false

    private var isSheetUp: Bool { isComposing || isShowingUnfinishedDeletes }

    /// Edit Text, Type and Star.
    var canAct: Bool { hasSelection && !isSheetUp }
    var canDelete: Bool { canAct && !isEditingText }
    var canOpenUnfinishedDeletes: Bool { hasUnfinishedDeletes && !isSheetUp }
}
