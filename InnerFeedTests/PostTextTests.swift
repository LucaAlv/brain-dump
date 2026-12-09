import Foundation
import SwiftData
import Testing

@Suite("Posting text")
struct PostTextTests {
    let store: TestStore
    let now = Date(timeIntervalSince1970: 1_795_000_000)

    init() throws { store = try TestStore() }

    var context: ModelContext { store.context }

    @Test func savesTheTrimmedTextAndReportsPosted() throws {
        let posted = try Post.postText("  Office days make me happier\n", now: now, in: context)
        #expect(posted)
        let posts = try context.fetch(Post.visibleDescriptor)
        #expect(posts.map(\.text) == ["Office days make me happier"])
        #expect(posts.first?.createdAt == now)
    }

    @Test(arguments: ["", " ", " \n\t "])
    func savesNothingAndReportsNothingPostedForBlankText(_ text: String) throws {
        let posted = try Post.postText(text, now: now, in: context)
        #expect(!posted)
        #expect(try context.fetch(FetchDescriptor<Post>()).isEmpty)
    }
}
