import Foundation
import Testing

@Suite("Composer router")
struct ComposerRouterTests {
    let a = UUID()
    let b = UUID()

    @Test func openingInAWindowOpensTheComposerThereOnly() {
        let router = ComposerRouter()
        router.openComposer(in: a)
        #expect(router.isComposing(in: a))
        #expect(!router.isComposing(in: b))
    }

    @Test func dismissingClosesTheComposerInThatWindow() {
        let router = ComposerRouter()
        router.openComposer(in: a)
        router.composerDismissed(in: b)
        #expect(router.isComposing(in: a))

        router.composerDismissed(in: a)
        #expect(!router.isComposing(in: a))
    }

    @Test func aRequestWithoutAWindowGoesToTheActiveOne() {
        let router = ComposerRouter()
        router.windowBecameActive(a)
        router.windowBecameActive(b)
        router.openComposer()
        #expect(router.isComposing(in: b))
        #expect(!router.isComposing(in: a))
    }

    @Test func aRequestBeforeAnyWindowWaitsForTheFirstOneOnce() {
        let router = ComposerRouter()
        router.openComposer()
        #expect(!router.isComposing(in: a))

        router.windowBecameActive(a)
        #expect(router.isComposing(in: a))

        router.composerDismissed(in: a)
        router.windowBecameActive(a)
        #expect(!router.isComposing(in: a))
    }

    @Test func aClosedWindowIsForgotten() {
        let router = ComposerRouter()
        router.windowBecameActive(a)
        router.openComposer()
        router.windowClosed(a)
        #expect(!router.isComposing(in: a))

        router.openComposer()
        #expect(!router.isComposing(in: a))
        router.windowBecameActive(b)
        #expect(router.isComposing(in: b))
    }

    @Test func aRepeatRequestWhileTheComposerIsShowingKeepsItAndAsksForFocus() {
        let router = ComposerRouter()
        router.openComposer(in: a)
        router.composerAppeared(in: a)
        let first = router.lastRequest

        router.openComposer(in: a)
        #expect(router.isComposing(in: a))
        #expect(router.lastRequest != first)
        #expect(router.lastRequest?.window == a)
    }

    @Test func aRepeatRequestWhenTheSheetNeverAppearedPresentsItAgain() {
        let router = ComposerRouter()
        router.openComposer(in: a)
        // The sheet missed its presentation, so a plain `true` again would change nothing.
        router.openComposer(in: a)
        #expect(!router.isComposing(in: a))

        router.retryPendingOpen()
        #expect(router.isComposing(in: a))
        router.retryPendingOpen()
        #expect(router.isComposing(in: a))
    }

    @Test func aRepeatRequestAfterTheComposerWentAwayPresentsItAgain() {
        let router = ComposerRouter()
        router.openComposer(in: a)
        router.composerAppeared(in: a)
        router.composerDisappeared(in: a)
        router.openComposer(in: a)
        #expect(!router.isComposing(in: a))
        router.retryPendingOpen()
        #expect(router.isComposing(in: a))
    }

    @Test func theComposeURLOpensTheComposerInItsWindow() {
        let router = ComposerRouter()
        #expect(router.handle(ComposerRouter.composeURL, in: a))
        #expect(router.isComposing(in: a))
        #expect(!router.isComposing(in: b))
    }

    @Test(arguments: ["innerfeed://compose/anything", "innerfeed://compose:99", "innerfeed://user@compose"])
    func aComposeURLWithAPathPortOrUserIsNotTheComposeLink(_ link: String) {
        let router = ComposerRouter()
        #expect(!router.handle(URL(string: link)!, in: a))
        #expect(!router.isComposing(in: a))
    }

    @Test(arguments: ["INNERFEED://compose", "innerfeed://Compose", "innerfeed://COMPOSE"])
    func theComposeURLSchemeAndHostAreCaseInsensitive(_ link: String) {
        let router = ComposerRouter()
        #expect(router.handle(URL(string: link)!, in: a))
        #expect(router.isComposing(in: a))
    }

    @Test(arguments: ["innerfeed://other", "https://example.com/compose", "innerfeed:compose"])
    func otherURLsChangeNothing(_ link: String) {
        let router = ComposerRouter()
        #expect(!router.handle(URL(string: link)!, in: a))
        #expect(!router.isComposing(in: a))
        #expect(router.lastRequest == nil)
    }
}
