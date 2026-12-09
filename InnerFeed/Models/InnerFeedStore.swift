import Foundation
import SwiftData

/// The one place that knows the schema and where the store lives.
enum InnerFeedStore {
    /// Every model in the store: the one list the schema, the CloudKit schema initialisation and the
    /// CloudKit rules test all read. No `VersionedSchema` yet: CloudKit only allows adding attributes, which
    /// SwiftData migrates by itself when the new attribute has a default.
    nonisolated static var models: [any PersistentModel.Type] { [Post.self, PostEvent.self, Attachment.self] }

    nonisolated static let schema = Schema(models)

    /// Shared by the iPhone and Mac apps and, later, their extensions. The `group.` form works on both
    /// platforms (macOS has accepted it since 2025).
    static let appGroupID = "group.de.lucaveh.InnerFeed"

    /// The app's one load of the store, started by whichever needs it first: a window or the Siri intent.
    /// Shared so two windows, or a window and an intent, can't run the store move twice.
    static let loading = Task { try await load() }

    /// Opens the store in the App Group container off the main thread, moving M1's store there from the
    /// app's own container on the first launch after updating. Without access to the App Group, opens the
    /// store where M1 kept it, so a signing problem can't lock the user out of their posts.
    static func load() async throws -> ModelContainer {
        let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
        // Spelled out rather than taken from ModelConfiguration: once the app has the App Group entitlement,
        // SwiftData's default location is in the group, not where M1 kept the store.
        return try await StoreMove.openInBackground(
            oldStore: URL.applicationSupportDirectory.appending(path: "InnerFeed.store"),
            newDirectory: group?.appending(path: "Library/Application Support/InnerFeed")
        ) { try container(at: $0) }
    }

    /// An empty store that lives only in memory, for previews and tests. Never syncs.
    static func inMemoryContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(
            "InnerFeed", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: configuration)
    }

    /// Opens the store file at `storeURL` with the app's schema, without syncing. Shared by the app and the
    /// tests.
    nonisolated static func container(at storeURL: URL) throws -> ModelContainer {
        try container(at: storeURL, sync: .off)
    }

    nonisolated private static func container(at storeURL: URL, sync: StoreSync) throws -> ModelContainer {
        try ModelContainer(for: schema, configurations: configuration(at: storeURL, sync: sync))
    }

    /// The store file at `storeURL`, syncing or not. The one place that builds a file configuration.
    nonisolated static func configuration(at storeURL: URL, sync: StoreSync) -> ModelConfiguration {
        ModelConfiguration("InnerFeed", schema: schema, url: storeURL, cloudKitDatabase: sync.cloudKitDatabase)
    }
}
