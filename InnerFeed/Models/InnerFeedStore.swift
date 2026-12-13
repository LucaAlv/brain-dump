import Foundation
import OSLog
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
    nonisolated static let appGroupID = "group.de.lucaveh.InnerFeed"

    /// The app's one load of the store, started by whichever needs it first: a window or the Siri intent.
    /// Shared so two windows, or a window and an intent, can't run the store move twice.
    static let loading = Task { try await load() }

    /// Opens the store in the App Group container off the main thread, moving M1's store there from the
    /// app's own container on the first launch after updating. Without access to the App Group, opens the
    /// store where M1 kept it, so a signing problem can't lock the user out of their posts. Syncs in the
    /// builds `StoreSync` allows; if CloudKit's setup fails, opens the store without sync.
    static func load() async throws -> ModelContainer {
        let sync = StoreSync.current
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(StoreSync.initializeSchemaArgument) {
            if sync == .cloudKit {
                await StoreSync.initializeCloudKitSchema()
            } else {
                syncLogger.notice("Didn't create the CloudKit schema: this build doesn't sync")
            }
        }
        #endif
        #if MAC_LOCAL_CHECK
        // Only in scripts/mac-local-check.sh's build, signed without the App Group entitlement: macOS still
        // returns the group's path there, and the sandbox refuses it. That build keeps its store in its own
        // container instead.
        let group: URL? = nil
        #else
        let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
        #endif
        // Spelled out rather than taken from ModelConfiguration: once the app has the App Group entitlement,
        // SwiftData's default location is in the group, not where M1 kept the store.
        return try await StoreMove.openInBackground(
            oldStore: URL.applicationSupportDirectory.appending(path: storeFileName),
            newDirectory: group.map(groupStoreDirectory(in:))
        ) { try open(at: $0, sync: sync) }
    }

    nonisolated static let storeFileName = "InnerFeed.store"

    /// The directory in the App Group container that holds the store and its sidecar files.
    nonisolated static func groupStoreDirectory(in groupContainer: URL) -> URL {
        groupContainer.appending(path: "Library/Application Support/InnerFeed")
    }

    enum ExtensionOpenError: Error, Equatable {
        /// The extension isn't signed for the App Group.
        case noAppGroup
        /// The app hasn't put its store into the group yet: it hasn't run since the update that moves it.
        case storeNotInGroupYet
    }

    /// How an extension opens the app's store in the App Group container. Never syncs: only the app
    /// mirrors, and it exports what an extension wrote the next time it runs. Never moves or creates a
    /// store, unlike `load()`: an empty group store made before the app moved M1's store there would hide
    /// the M1 posts.
    nonisolated static func openForExtension() throws -> ModelContainer {
        try openForExtension(
            groupContainer: FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
        )
    }

    nonisolated static func openForExtension(groupContainer: URL?) throws -> ModelContainer {
        guard let groupContainer else { throw ExtensionOpenError.noAppGroup }
        let store = groupStoreDirectory(in: groupContainer).appending(path: storeFileName)
        guard FileManager.default.fileExists(atPath: store.path) else { throw ExtensionOpenError.storeNotInGroupYet }
        return try container(at: store)
    }

    /// An empty store that lives only in memory, for previews and tests. Never syncs.
    static func inMemoryContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(
            "InnerFeed", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: configuration)
    }

    /// The app's open: the store file at `storeURL`, syncing as `sync` says. If the syncing open throws (a
    /// CloudKit setup problem), opens the same file without sync, so the posts stay available and the store
    /// move doesn't take it for a store that won't open and roll back. What's written meanwhile is exported
    /// once sync works. Throws only if the store doesn't open even locally. `open` is for the tests.
    nonisolated static func open(
        at storeURL: URL,
        sync: StoreSync,
        using open: (URL, StoreSync) throws -> ModelContainer = container(at:sync:)
    ) throws -> ModelContainer {
        guard sync != .off else { return try open(storeURL, .off) }
        do {
            let container = try open(storeURL, sync)
            syncLogger.notice("Opened the store, syncing through CloudKit")
            return container
        } catch {
            syncLogger.error("Opened the store without sync because CloudKit's setup failed: \(String(describing: error), privacy: .public)")
            return try open(storeURL, .off)
        }
    }

    /// Opens the store file at `storeURL` without syncing. For the tests and the extensions; the app opens
    /// its store with `open(at:sync:)`.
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

nonisolated private let syncLogger = Logger(subsystem: "de.lucaveh.InnerFeed", category: "sync")
