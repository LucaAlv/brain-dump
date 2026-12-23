import Foundation
import Observation
import SwiftData

/// One share, from opening the store and reading what was shared to the saved post.
@Observable
final class ShareModel {
    enum Phase: Equatable {
        case loading
        case ready
        case saving
        case saved
        /// Nothing can be saved, for this reason.
        case blocked(AttributedString)
    }

    var note = ""
    private(set) var phase = Phase.loading
    private(set) var content = SharedContent()
    /// The last save failed; Post tries again.
    private(set) var saveFailed = false

    @ObservationIgnored private let providers: [NSItemProvider]
    @ObservationIgnored private let contentText: String
    @ObservationIgnored private var container: ModelContainer?

    init(items: [NSExtensionItem]) {
        providers = items.flatMap { $0.attachments ?? [] }
        contentText = items.compactMap(\.attributedContentText?.string).joined(separator: "\n\n")
    }

    /// How many photo tiles to hold room for while they load.
    var expectedPhotos: Int { min(SharedContentLoader.photoCount(in: providers), Post.maxPhotos) }

    var hasNote: Bool { !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Whether swiping the sheet away would lose something: a note, or a save under way.
    var holdsSheet: Bool {
        switch phase {
        case .loading, .ready: hasNote
        case .saving: true
        case .saved, .blocked: false
        }
    }

    /// The one message about what won't be, or wasn't, saved.
    var message: AttributedString? {
        if case .blocked(let reason) = phase { return reason }
        return saveFailed ? SharedContent.saveFailed : content.photoMessage
    }

    /// Opens the store alongside reading the content, so a store that can't be used shows before a note is typed.
    func start() async {
        let loading = Task { await SharedContentLoader.load(providers, contentText: contentText) }
        do {
            container = try await Self.openStore()
        } catch {
            AppLog.failure(AppLog.save, "sharePost", reason: "storeNotOpened", error: error)
            phase = .blocked(SharedContent.message(forOpenError: error))
            return
        }
        content = await loading.value
        phase = content.canPost ? .ready : .blocked(SharedContent.nothingReadable)
    }

    @concurrent private static func openStore() async throws -> ModelContainer {
        try InnerFeedStore.openForExtension()
    }

    /// Saves the post. Returns whether this call saved it: a second tap while a save runs, or after it
    /// worked, does nothing.
    func post() async -> Bool {
        guard phase == .ready, let container else { return false }
        phase = .saving
        saveFailed = false
        // A few frames, so the spinner is drawn before the save takes the main actor. The save can wait there
        // while the app writes to the same store.
        try? await Task.sleep(for: .milliseconds(50))
        do {
            guard try content.save(note: note, now: .now, in: container) else { throw CocoaError(.fileWriteUnknown) }
            phase = .saved
            return true
        } catch {
            AppLog.failure(AppLog.save, "sharePost", reason: "saveFailed", error: error)
            saveFailed = true
            phase = .ready
            return false
        }
    }
}
