import Foundation
import Testing

/// Which sheet the Mac window shows (`MacSheet`), together with the router that raises the composer.
@Suite("Mac sheets")
struct MacSheetTests {
    let router = ComposerRouter()
    let window = UUID()
    var sheets = MacSheet()

    var isComposing: Bool { router.isComposing(in: window) }
    var shown: MacSheet.Sheet? { sheets.shown(isComposing: isComposing) }

    /// The window's reaction to a compose request, and to the composer's flag changing.
    mutating func compose() {
        router.openComposer(in: window)
        sheets.composerRequested()
    }

    mutating func appear(_ sheet: MacSheet.Sheet) {
        sheets.appeared(sheet)
        if sheet == .composer { router.composerAppeared(in: window) }
    }

    /// The person closes the sheet that is up: SwiftUI clears the binding, without saying for which sheet.
    mutating func dismiss() {
        if sheets.dismissed(isComposing: isComposing) == .composer { router.composerDismissed(in: window) }
    }

    @Test mutating func unfinishedDeletesOpensAndCloses() {
        #expect(shown == nil)
        sheets.openUnfinishedDeletes()
        #expect(shown == .unfinishedDeletes)
        appear(.unfinishedDeletes)
        #expect(shown == .unfinishedDeletes)
        dismiss()
        sheets.closed()
        #expect(shown == nil)
    }

    /// ⌘N, the compose link and the Siri intent all come through the router. The first sheet closes before
    /// the composer opens: swapped in place, the composer gets no keyboard and can't be closed.
    @Test mutating func theComposerReplacesUnfinishedDeletesOnceThatHasClosed() {
        sheets.openUnfinishedDeletes()
        appear(.unfinishedDeletes)
        compose()
        #expect(shown == nil)
        sheets.closed()
        #expect(shown == .composer)
    }

    @Test mutating func closingTheComposerBringsNoSheetBack() {
        sheets.openUnfinishedDeletes()
        appear(.unfinishedDeletes)
        compose()
        sheets.closed()
        appear(.composer)
        #expect(shown == .composer)
        dismiss()
        #expect(shown == nil)
        sheets.closed()
        #expect(shown == nil)
        #expect(!isComposing)
    }

    /// The replaced sheet can report its dismissal after the composer was asked for.
    @Test mutating func theReplacedSheetsLateDismissalKeepsTheComposer() {
        sheets.openUnfinishedDeletes()
        appear(.unfinishedDeletes)
        compose()
        dismiss()
        sheets.closed()
        #expect(shown == .composer)
    }

    /// The router lowers its flag and raises it again when the composer missed its presentation. A sheet
    /// in between would make it miss again.
    @Test mutating func noSheetIsUpWhileTheRouterRetries() {
        sheets.openUnfinishedDeletes()
        appear(.unfinishedDeletes)
        compose()
        sheets.closed()
        compose()
        #expect(shown == nil)
        router.retryPendingOpen()
        #expect(shown == .composer)
    }

    /// Only when nothing follows does the closing sheet hand the keyboard to the list; otherwise it would
    /// take it from the composer.
    @Test mutating func theListGetsTheKeyboardOnlyWhenNoSheetFollows() {
        sheets.openUnfinishedDeletes()
        appear(.unfinishedDeletes)
        compose()
        sheets.closed()
        #expect(!sheets.listGetsKeyboard(isComposing: isComposing))

        appear(.composer)
        dismiss()
        sheets.closed()
        #expect(sheets.listGetsKeyboard(isComposing: isComposing))
    }
}
