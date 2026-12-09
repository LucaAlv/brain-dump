import CoreData
import Foundation
import OSLog
import SwiftData
#if os(macOS)
import Security
#endif

/// Whether the store syncs through CloudKit's private database.
///
/// Our own type rather than SwiftData's `CloudKitDatabase`, which tests can't compare.
nonisolated enum StoreSync: Equatable, Sendable {
    case off
    case cloudKit

    /// Which builds sync:
    /// - **The simulator never does.** An ad-hoc signed simulator build (`/verify`) carries the entitlement,
    ///   but it is for trying things, and its posts would reach the owner's devices.
    /// - **A build without the entitlement can't.** CloudKit traps when it's asked for a container the app
    ///   isn't entitled to, so an unsigned Mac build (`CODE_SIGNING_ALLOWED=NO`) would crash at launch.
    /// - **Every other build does, Debug included:** the builds installed from Xcode are the ones in use.
    static func choose(isSimulator: Bool, isEntitled: Bool) -> StoreSync {
        !isSimulator && isEntitled ? .cloudKit : .off
    }

    /// This build's choice.
    static var current: StoreSync {
        #if targetEnvironment(simulator)
        choose(isSimulator: true, isEntitled: isEntitled)
        #else
        choose(isSimulator: false, isEntitled: isEntitled)
        #endif
    }

    /// Whether this process is signed for the container. Checked at runtime on the Mac, where a build may be
    /// unsigned; on iPhone every device build is signed.
    static var isEntitled: Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let containers = SecTaskCopyValueForEntitlement(
            task, "com.apple.developer.icloud-container-identifiers" as CFString, nil
        )
        return (containers as? [String])?.contains(containerID) == true
        #else
        true
        #endif
    }

    /// Also in `InnerFeed.entitlements`. Never change it: the data stays in the container it was synced to.
    static let containerID = "iCloud.de.lucaveh.InnerFeed"

    /// The one place that maps the choice to SwiftData's setting. Never leave a configuration on SwiftData's
    /// default, `.automatic`, which syncs as soon as the process has the entitlement: tests and previews too.
    var cloudKitDatabase: ModelConfiguration.CloudKitDatabase {
        switch self {
        case .off: .none
        case .cloudKit: .private(Self.containerID)
        }
    }
}

extension StoreSync {
    /// Kept for the app's lifetime.
    @MainActor private static var refresher: StoreSyncRefresher?

    /// Starts logging how sync goes and, in a build that syncs, asking CloudKit for changes while the app
    /// is on screen. Call once, at launch.
    @MainActor static func startWatching() {
        StoreSyncLog.start()
        guard current == .cloudKit else { return }
        let refresher = StoreSyncRefresher()
        refresher.start()
        self.refresher = refresher
    }
}

/// Logs how CloudKit sync goes, which nothing in the app shows: whether the build syncs, a setup that
/// worked, and each import and export that failed, with its error's codes (never its records).
nonisolated enum StoreSyncLog {
    static func start() {
        syncLogger.notice("This build syncs through CloudKit: \(StoreSync.current == .cloudKit, privacy: .public)")
        NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: nil, queue: nil
        ) { note in
            let key = NSPersistentCloudKitContainer.eventNotificationUserInfoKey
            guard let event = note.userInfo?[key] as? NSPersistentCloudKitContainer.Event, event.endDate != nil
            else { return }
            let type = switch event.type {
            case .setup: "setup"
            case .import: "import"
            case .export: "export"
            @unknown default: "event"
            }
            if let error = event.error as? NSError {
                var inner = error
                while let next = inner.userInfo[NSUnderlyingErrorKey] as? NSError { inner = next }
                syncLogger.error("CloudKit \(type, privacy: .public) failed: \(error.domain, privacy: .public) \(error.code, privacy: .public), innermost \(inner.domain, privacy: .public) \(inner.code, privacy: .public)")
            } else if event.type == .setup {
                syncLogger.notice("CloudKit setup done")
            }
        }
    }
}

#if DEBUG
extension StoreSync {
    /// Run the app once with this launch argument, on a signed device, before deploying the schema to
    /// CloudKit's production environment (the first TestFlight build).
    static let initializeSchemaArgument = "-initializeCloudKitSchema"

    /// Creates every record type and field in CloudKit's development environment. CloudKit only creates a
    /// field once a record with a value for it syncs, and some are nil in every post so far (an event's
    /// `previousText`, `deletionRequestedAt`, a photo's asset). Apple's `initializeCloudKitSchema()` uploads
    /// one record per type with every field filled, then deletes those records. Runs against a scratch store
    /// in the temporary directory, removed afterwards, so the real store is never touched. Logs a failure
    /// instead of throwing, so it can't keep the store from opening.
    @concurrent static func initializeCloudKitSchema() async {
        autoreleasepool {
            guard let model = NSManagedObjectModel.makeManagedObjectModel(for: InnerFeedStore.models) else {
                syncLogger.error("Couldn't create the CloudKit schema: no model for the schema")
                return
            }
            let directory = FileManager.default.temporaryDirectory.appending(path: "CloudKitSchema-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: directory) }
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                let description = NSPersistentStoreDescription(url: directory.appending(path: "Schema.store"))
                description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: containerID)
                description.setOption(true as NSNumber, forKey: NSPersistentHistoryTrackingKey)
                // Loads before `loadPersistentStores` returns, so the schema can be initialised right after.
                description.shouldAddStoreAsynchronously = false
                let container = NSPersistentCloudKitContainer(name: "CloudKitSchema", managedObjectModel: model)
                container.persistentStoreDescriptions = [description]
                var loadError: (any Error)?
                container.loadPersistentStores { _, error in loadError = error }
                if let loadError { throw loadError }
                try container.initializeCloudKitSchema()
                for store in container.persistentStoreCoordinator.persistentStores {
                    try container.persistentStoreCoordinator.remove(store)
                }
                syncLogger.notice("Created the CloudKit schema in the development environment")
            } catch {
                syncLogger.error("Couldn't create the CloudKit schema: \(String(describing: error), privacy: .public)")
            }
        }
    }
}
#endif

nonisolated private let syncLogger = Logger(subsystem: "de.lucaveh.InnerFeed", category: "sync")
