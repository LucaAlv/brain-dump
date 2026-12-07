import Foundation
import OSLog

/// Moves the store from the app's own container into the App Group container, once, without losing
/// anything if the app is killed partway through.
///
/// The old store is closed at launch, so its files are copied as they are: the store, its `-wal` and
/// `-shm`, and the `.<name>_SUPPORT` folder that holds the photos stored outside the database.
struct StoreMove {
    enum Failure: Error, Equatable {
        /// A staged copy didn't match the old file it was copied from. Nothing was committed.
        case copyDiffers(item: String)
    }

    /// M1's store file in the app's own container.
    let oldStore: URL
    /// The directory in the App Group container that holds the store and its sidecar files.
    let newDirectory: URL

    var newStore: URL { newDirectory.appending(path: oldStore.lastPathComponent) }

    /// Where the copy is assembled. Renaming it to `newDirectory` commits the move in one step.
    var staging: URL {
        newDirectory.deletingLastPathComponent().appending(path: newDirectory.lastPathComponent + ".partial")
    }

    /// Written into the staged copy before the commit, so it exists exactly when the moved store does.
    /// Holds the old store file's creation date, to tell the moved store from one created there later.
    var moveRecord: URL { newDirectory.appending(path: "moved-from-app-container") }

    /// The old store's files, removed in this order. The store file goes last, so an interrupted removal
    /// still shows which store the leftovers belong to.
    private var oldItems: [URL] {
        let directory = oldStore.deletingLastPathComponent()
        let name = oldStore.lastPathComponent
        return [
            directory.appending(path: name + "-wal"),
            directory.appending(path: name + "-shm"),
            directory.appending(path: "." + oldStore.deletingPathExtension().lastPathComponent + "_SUPPORT"),
            oldStore,
        ]
    }

    private var existingOldItems: [URL] { oldItems.filter { exists($0) } }

    /// Opens the store in the group, moving it there first if it is still in the app's own container.
    ///
    /// - `newDirectory` has a move record: open it, then remove the old store if it is the one that was
    ///   moved (absent, or created when the record says). A later store at the old location is kept.
    /// - No old store: a fresh install, or moved long ago. Open (or create) the store in the group.
    /// - Old store, and a group store without a move record: something else created the group store.
    ///   Open it and keep the old store.
    /// - Otherwise move: copy into `staging`, compare every file byte for byte, write the move record,
    ///   rename `staging` to `newDirectory` in one step, open the moved store, then remove the old files,
    ///   the store file last. The old store is only removed once the copy matched and the moved store opened.
    func run<Store>(open: (URL) throws -> Store) throws -> Store {
        if exists(moveRecord) {
            let store = try open(newStore)
            if (try? oldStoreWasMoved()) == true {
                removeOldStoreLoggingFailure()
            } else {
                logger.notice("Kept a store at the old location that was created after the move")
            }
            return store
        }
        guard exists(oldStore) else {
            if exists(staging) { try FileManager.default.removeItem(at: staging) }
            if !exists(newDirectory) {
                try FileManager.default.createDirectory(at: newDirectory, withIntermediateDirectories: true)
                logger.notice("Created a new store in the App Group container")
            }
            return try open(newStore)
        }
        if exists(newDirectory) {
            logger.notice("Kept the old store because the group already has a store that wasn't moved there")
            return try open(newStore)
        }
        try stage()
        try commit()
        let store = try open(newStore)
        logger.notice("Moved the store into the App Group container")
        removeOldStoreLoggingFailure()
        return store
    }

    /// Once the moved store is open, a failed removal must not stop the app: the next launch retries it.
    private func removeOldStoreLoggingFailure() {
        do {
            try removeOldStore()
        } catch {
            logger.error("Couldn't remove the old store yet: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Copies every old file that exists into a fresh `staging` directory.
    func stage() throws {
        let fileManager = FileManager.default
        if exists(staging) { try fileManager.removeItem(at: staging) }
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: true)
        for item in existingOldItems {
            try fileManager.copyItem(at: item, to: staging.appending(path: item.lastPathComponent))
        }
    }

    /// Checks the staged copy against the old files, writes the move record and renames `staging` to
    /// `newDirectory`. Throws, committing nothing, if any staged file differs from its original.
    func commit() throws {
        for item in existingOldItems {
            let staged = staging.appending(path: item.lastPathComponent)
            guard FileManager.default.contentsEqual(atPath: item.path, andPath: staged.path) else {
                throw Failure.copyDiffers(item: item.lastPathComponent)
            }
        }
        let created = try creationDate(of: oldStore)
        try Data(String(created.timeIntervalSinceReferenceDate).utf8)
            .write(to: staging.appending(path: moveRecord.lastPathComponent))
        // Both directories share a parent, so the rename is atomic.
        guard rename(staging.path, newDirectory.path) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    /// Deletes the old store's files, the store file last.
    func removeOldStore() throws {
        for item in existingOldItems {
            try FileManager.default.removeItem(at: item)
        }
    }

    /// Whether the store at the old location, if any, is the one the move record describes.
    private func oldStoreWasMoved() throws -> Bool {
        guard exists(oldStore) else { return true }
        let record = String(decoding: try Data(contentsOf: moveRecord), as: UTF8.self)
        guard let recorded = TimeInterval(record) else { return false }
        return try creationDate(of: oldStore).timeIntervalSinceReferenceDate == recorded
    }

    private func creationDate(of url: URL) throws -> Date {
        guard let date = try url.resourceValues(forKeys: [.creationDateKey]).creationDate else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        return date
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
}

private let logger = Logger(subsystem: "de.lucaveh.InnerFeed", category: "store")
