import Foundation
import Testing

@Suite("Composer router")
struct ComposerRouterTests {
    @Test func aComposeURLBeforeTheTimelineAppearsOpensTheComposerOnce() {
        let router = ComposerRouter()
        #expect(router.handle(ComposerRouter.composeURL))
        #expect(router.isComposing)
        #expect(router.requests == 1)

        router.isComposing = false
        #expect(!router.isComposing)
        #expect(router.requests == 1)
    }

    @Test func aRequestWhileTheComposerIsUpKeepsOneSheetAndCountsTheRequest() {
        let router = ComposerRouter()
        router.openComposer()
        #expect(router.isComposing)
        #expect(router.requests == 1)

        router.openComposer()
        #expect(router.isComposing)
        #expect(router.requests == 2)

        router.isComposing = false
        #expect(!router.isComposing)
        #expect(router.requests == 2)
    }

    @Test func theComposeURLSchemeIsCaseInsensitive() {
        let router = ComposerRouter()
        #expect(router.handle(URL(string: "INNERFEED://compose")!))
        #expect(router.isComposing)
    }

    @Test(arguments: ["innerfeed://other", "https://example.com/compose", "innerfeed:compose"])
    func otherURLsChangeNothing(_ link: String) {
        let router = ComposerRouter()
        #expect(!router.handle(URL(string: link)!))
        #expect(!router.isComposing)
        #expect(router.requests == 0)
    }
}
