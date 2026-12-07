import Foundation
import SwiftData

/// The one place that knows the schema and where the store lives.
enum InnerFeedStore {
    static let schema = Schema([Post.self, PostEvent.self, Attachment.self])

    /// Shared by the iPhone and Mac apps and, later, their extensions. The `group.` form works on both
    /// platforms (macOS has accepted it since 2025).
    static let appGroupID = "group.de.lucaveh.InnerFeed"

    enum Failure: Error {
        /// The app has no access to the App Group container, so it can't open the store.
        case noAppGroupContainer
    }

    /// Opens the store in the App Group container, moving M1's store there from the app's own container
    /// on the first launch after updating.
    static func container(inMemory: Bool = false) throws -> ModelContainer {
        if inMemory {
            let configuration = ModelConfiguration("InnerFeed", schema: schema, isStoredInMemoryOnly: true)
            return try ModelContainer(for: schema, configurations: configuration)
        }
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) else {
            throw Failure.noAppGroupContainer
        }
        // Spelled out rather than taken from ModelConfiguration: once the app has the App Group entitlement,
        // SwiftData's default location is in the group, not where M1 kept the store.
        let move = StoreMove(
            oldStore: URL.applicationSupportDirectory.appending(path: "InnerFeed.store"),
            newDirectory: group.appending(path: "Library/Application Support/InnerFeed")
        )
        return try move.run { try container(at: $0) }
    }

    /// Opens the store file at `storeURL` with the app's schema. Shared by the app and the tests.
    static func container(at storeURL: URL) throws -> ModelContainer {
        let configuration = ModelConfiguration("InnerFeed", schema: schema, url: storeURL)
        return try ModelContainer(for: schema, configurations: configuration)
    }
}
