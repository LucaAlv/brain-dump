import Foundation
import SwiftData

/// The one place that knows the schema and where the store lives.
enum InnerFeedStore {
    static let schema = Schema([Post.self, PostEvent.self, Attachment.self])

    static func container(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration("InnerFeed", schema: schema, isStoredInMemoryOnly: inMemory)
        return try ModelContainer(for: schema, configurations: configuration)
    }
}
