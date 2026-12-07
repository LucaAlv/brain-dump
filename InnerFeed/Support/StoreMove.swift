import Foundation
import OSLog

/// Moves the store from the app's own container into the App Group container, once, without losing
/// anything if the app is killed partway through.
///
/// The old store is closed at launch, so its files are copied as they are: the store, its `-wal` and
/// `-shm`, and the `.<name>_SUPPORT` folder that holds the photos stored outside the database.
///
/// Nonisolated so the move, which copies and compares every photo, runs off the main thread.
nonisolated struct StoreMove {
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
    /// Holds a `Record` of the old store, to tell the moved store from one created or written there later.
    var moveRecord: URL { newDirectory.appending(path: "moved-from-app-container") }

    /// What the old store looked like when it was moved.
    struct Record: Codable, Equatable {
        struct File: Codable, Equatable {
            var modified: TimeInterval
            var size: Int
        }

        /// The old store file's creation date.
        var created: TimeInterval
        /// The database files that existed at the move, by name. Every write to the database changes the
        /// store or its `-wal`, or creates a `-wal`, so a write after the move shows up here. Photos are
        /// only added together with a write, so the `_SUPPORT` folder needs no entry.
        var files: [String: File]
    }

    /// The store, its `-wal` and its `-shm`, in the order they are removed. The store file goes last, so an
    /// interrupted removal still shows which store the leftovers belong to.
    private var databaseFiles: [URL] {
        let directory = oldStore.deletingLastPathComponent()
        let name = oldStore.lastPathComponent
        return [directory.appending(path: name + "-wal"), directory.appending(path: name + "-shm"), oldStore]
    }

    /// The old store's files, removed in this order.
    private var oldItems: [URL] {
        let support = oldStore.deletingLastPathComponent()
            .appending(path: "." + oldStore.deletingPathExtension().lastPathComponent + "_SUPPORT")
        var items = databaseFiles
        items.insert(support, at: items.count - 1)
        return items
    }

    private var existingOldItems: [URL] { oldItems.filter { exists($0) } }

    /// Opens the store off the main thread, so a long move can't hold up the launch. With an App Group,
    /// runs the move into `newDirectory`. Without one, opens (or creates) the store at `oldStore`, where
    /// M1 kept it; a later launch that has the group moves it then.
    @concurrent static func openInBackground<Store: Sendable>(
        oldStore: URL, newDirectory: URL?, open: @Sendable (URL) throws -> Store
    ) async throws -> Store {
        guard let newDirectory else {
            logger.error("No App Group container, so the store was opened in the app's own container")
            try FileManager.default.createDirectory(
                at: oldStore.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            return try open(oldStore)
        }
        return try StoreMove(oldStore: oldStore, newDirectory: newDirectory).run(open: open)
    }

    /// Opens the store in the group, moving it there first if it is still in the app's own container.
    ///
    /// - `newDirectory` has a move record: open it, then remove the old store if it is the one that was
    ///   moved (absent, or every file still as the record says). A store at the old location that was
    ///   created or written after the move is kept.
    /// - No old store: a fresh install, or moved long ago. Open (or create) the store in the group.
    /// - Old store, and a group store without a move record: something else created the group store.
    ///   Open it and keep the old store.
    /// - Otherwise move: copy into `staging`, compare every file byte for byte, write the move record, sync
    ///   it all to disk, rename `staging` to `newDirectory` in one step, open the moved store, then remove
    ///   the old files, the store file last. The old store is only removed once the copy matched and the
    ///   moved store opened. If the moved store doesn't open, the move is rolled back and the old store
    ///   opened instead; the next launch tries again.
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
        let store: Store
        do {
            store = try open(newStore)
        } catch {
            // Undo the move rather than leave a committed store that every later launch fails to open.
            logger.error("Rolled back the move because the moved store didn't open: \(error.localizedDescription, privacy: .public)")
            try rollBack()
            return try open(oldStore)
        }
        logger.notice("Moved the store into the App Group container")
        removeOldStoreLoggingFailure()
        return store
    }

    /// Undoes a commit by renaming `newDirectory` back to `staging`, which the next move replaces.
    private func rollBack() throws {
        guard rename(newDirectory.path, staging.path) == 0 else { throw currentPOSIXError() }
        try sync(staging.deletingLastPathComponent(), full: true)
        try? FileManager.default.removeItem(at: staging)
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
        try JSONEncoder().encode(currentRecord())
            .write(to: staging.appending(path: moveRecord.lastPathComponent))
        // The old store is removed right after this, so the copy has to be on the disk before the rename
        // commits it, and the rename before the removal.
        try syncStaging()
        // Both directories share a parent, so the rename is atomic.
        guard rename(staging.path, newDirectory.path) == 0 else { throw currentPOSIXError() }
        try sync(newDirectory.deletingLastPathComponent(), full: true)
    }

    /// Syncs every staged file and folder, then the drive's cache once for all of them.
    private func syncStaging() throws {
        let items = FileManager.default.enumerator(at: staging, includingPropertiesForKeys: nil)?.allObjects ?? []
        for case let item as URL in items {
            try sync(item, full: false)
        }
        try sync(staging, full: true)
    }

    /// Deletes the old store's files, the store file last.
    func removeOldStore() throws {
        for item in existingOldItems {
            try FileManager.default.removeItem(at: item)
        }
    }

    /// Whether the store at the old location, if any, is the one the move record describes. Files the
    /// record lists may be gone, removed by an interrupted cleanup, but every file still there must match.
    private func oldStoreWasMoved() throws -> Bool {
        guard exists(oldStore) else { return true }
        guard let recorded = try? JSONDecoder().decode(Record.self, from: Data(contentsOf: moveRecord)) else {
            return false
        }
        let current = try currentRecord()
        return current.created == recorded.created
            && current.files.allSatisfy { name, file in recorded.files[name] == file }
    }

    /// The old store as it is now.
    private func currentRecord() throws -> Record {
        guard let created = try oldStore.resourceValues(forKeys: [.creationDateKey]).creationDate else {
            throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: oldStore.path])
        }
        var files: [String: Record.File] = [:]
        for file in databaseFiles where exists(file) {
            let values = try file.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            guard let modified = values.contentModificationDate, let size = values.fileSize else {
                throw CocoaError(.fileReadUnknown, userInfo: [NSFilePathErrorKey: file.path])
            }
            files[file.lastPathComponent] = Record.File(modified: modified.timeIntervalSinceReferenceDate, size: size)
        }
        return Record(created: created.timeIntervalSinceReferenceDate, files: files)
    }

    /// Forces `url`'s data, or a directory's list of entries, out to the drive. `full` also makes the drive
    /// write out its cache (`F_FULLFSYNC`), which covers everything synced before it.
    private func sync(_ url: URL, full: Bool) throws {
        let descriptor = Darwin.open(url.path, O_RDONLY)
        guard descriptor >= 0 else { throw currentPOSIXError() }
        defer { close(descriptor) }
        // Not every file system supports F_FULLFSYNC; plain fsync is the best those offer.
        if full, fcntl(descriptor, F_FULLFSYNC) == 0 { return }
        guard fsync(descriptor) == 0 else { throw currentPOSIXError() }
    }

    private func currentPOSIXError() -> POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }
}

nonisolated private let logger = Logger(subsystem: "de.lucaveh.InnerFeed", category: "store")
