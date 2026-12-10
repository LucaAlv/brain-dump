import Foundation
import SwiftData

/// What a post is. Set at capture or later in the sift; most posts stay untyped.
enum PostKind: String, CaseIterable, Sendable {
    case untyped, idea, learning, quote
}

/// One captured thought. Every attribute has a default so CloudKit can sync it.
///
/// Every attribute name here, in `PostEvent` and in `Attachment` is a CloudKit field (`CD_kindRaw`, ...),
/// and so are the raw values stored in `kindRaw`. Once the schema is deployed to production (the first
/// TestFlight build) they can never be renamed or removed, only added to.
///
/// Reserved for M3, added then with these names, following the `kindRaw` convention:
/// - `statusRaw: String = "active"`, with the values `active`, `outdated`, `retired`, `letGo`, `actedOn`;
/// - `nextEligibleAt: Date?`, when the feed may show the post again.
@Model
final class Post {
    var id: UUID = UUID()
    var createdAt: Date = Date.distantPast
    var updatedAt: Date = Date.distantPast
    var text: String = ""
    var kindRaw: String = PostKind.untyped.rawValue
    var isStarred: Bool = false
    /// Set while the delete can still be undone; the post is hidden from then on.
    var deletionRequestedAt: Date?
    @Relationship(deleteRule: .cascade, inverse: \PostEvent.post) var events: [PostEvent]? = []
    @Relationship(deleteRule: .cascade, inverse: \Attachment.post) var attachments: [Attachment]? = []

    init(text: String, now: Date) {
        self.text = text
        createdAt = now
        updatedAt = now
    }

    var kind: PostKind {
        get { PostKind(rawValue: kindRaw) ?? .untyped }
        set { kindRaw = newValue.rawValue }
    }

    /// The post's photos in the order they were added.
    var photos: [Attachment] {
        (attachments ?? []).sorted { $0.order < $1.order }
    }

    /// Everything that happened to the post, oldest first.
    var history: [PostEvent] {
        (events ?? []).sorted { $0.date < $1.date }
    }

    /// When the text was last changed, or nil if it never was. Unlike `updatedAt`, starring and retyping don't count.
    var lastEditedAt: Date? {
        history.last { $0.kind == .edited }?.date
    }
}

extension Post {
    /// Posts not waiting to be deleted. Shared by the timeline's query and the tests.
    static let visiblePredicate = #Predicate<Post> { $0.deletionRequestedAt == nil }

    /// The post with this id while it's visible. The detail screen looks its post up with it rather than
    /// hold the model, which another device's delete can remove.
    static func visiblePredicate(id: UUID) -> Predicate<Post> {
        #Predicate { $0.id == id && $0.deletionRequestedAt == nil }
    }

    /// The timeline's posts, newest first.
    static var visibleDescriptor: FetchDescriptor<Post> {
        FetchDescriptor(predicate: visiblePredicate, sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
    }

    static let maxPhotos = 4

    /// Saves a new post with its text trimmed and up to `maxPhotos` photos. Returns nil, saving nothing,
    /// when there is neither text nor a photo.
    @discardableResult
    static func create(
        text: String,
        photos: [PreparedPhoto] = [],
        kind: PostKind = .untyped,
        isStarred: Bool = false,
        now: Date,
        in context: ModelContext
    ) throws -> Post? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !photos.isEmpty else { return nil }
        let post = Post(text: trimmed, now: now)
        post.kind = kind
        post.isStarred = isStarred
        context.insert(post)
        post.events = [PostEvent(.created, date: now)]
        post.attachments = photos.prefix(maxPhotos).enumerated().map { Attachment($1, order: $0) }
        try context.save()
        return post
    }

    /// Replaces the text, keeping the earlier wording in history. Creation time never changes.
    /// Only a post with photos may be left without text.
    func edit(text newText: String, now: Date, in context: ModelContext) throws {
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != text, !trimmed.isEmpty || !photos.isEmpty else { return }
        let previous = text
        text = trimmed
        updatedAt = now
        log(PostEvent(.edited, date: now, previousText: previous))
        try context.save()
    }

    /// Saves what was typed into a field that showed `shown`. Does nothing if the field still shows it, so
    /// a screen left open never writes its old wording over an edit another device made meanwhile.
    func edit(text newText: String, typedOver shown: String, now: Date, in context: ModelContext) throws {
        guard newText != shown else { return }
        try edit(text: newText, now: now, in: context)
    }

    func setKind(_ newKind: PostKind, now: Date, in context: ModelContext) throws {
        guard newKind != kind else { return }
        kind = newKind
        updatedAt = now
        log(PostEvent(.retyped, date: now, newValue: newKind.rawValue))
        try context.save()
    }

    func setStarred(_ starred: Bool, now: Date, in context: ModelContext) throws {
        guard starred != isStarred else { return }
        isStarred = starred
        updatedAt = now
        log(PostEvent(.starred, date: now, newValue: String(starred)))
        try context.save()
    }

    /// Hides the post. The request syncs, so the post is hidden on every device. The window that asked
    /// deletes it for real with `finishDeletions` once the undo window has passed; if it can't (the app was
    /// closed), any device's `sweepDeletions` does once the request is abandoned.
    func requestDeletion(now: Date, in context: ModelContext) throws {
        deletionRequestedAt = now
        try context.save()
    }

    /// Shows the post with this id again if it is still waiting to be deleted. Returns false if it isn't,
    /// as when another device's sweep deleted it meanwhile. Takes an id, not the post, so it never touches
    /// a model that an import from another device deleted.
    @discardableResult
    static func undoDeletion(of id: UUID, in context: ModelContext) throws -> Bool {
        let descriptor = FetchDescriptor<Post>(predicate: #Predicate { $0.id == id && $0.deletionRequestedAt != nil })
        guard let post = try context.fetch(descriptor).first else { return false }
        post.deletionRequestedAt = nil
        try context.save()
        return true
    }

    /// How long a delete can be undone.
    static let undoWindow: TimeInterval = 5

    /// Deletes, with their history and photos, those of the posts with these ids whose undo window has passed
    /// by `now`, and returns the ids of those still inside it. For the window that asked for the deletes: it
    /// compares its own clock with its own timestamps. Skips posts that are gone (another device deleted
    /// them), no longer waiting (undone), or unknown.
    @discardableResult
    static func finishDeletions(of ids: [UUID], now: Date, in context: ModelContext) throws -> [UUID] {
        let cutoff = now.addingTimeInterval(-undoWindow)
        let waiting = try context.fetch(FetchDescriptor<Post>(
            predicate: #Predicate { ids.contains($0.id) && $0.deletionRequestedAt != nil }
        ))
        var stillUndoable: Set<UUID> = []
        for post in waiting {
            if let requested = post.deletionRequestedAt, requested <= cutoff {
                context.delete(post)
            } else {
                stillUndoable.insert(post.id)
            }
        }
        try context.save()
        return ids.filter(stillUndoable.contains)
    }

    /// How old a delete request must be before any device deletes the post: well past the undo window, so
    /// clocks up to 55 s apart can't delete a post while the device that asked can still undo it.
    static let abandonedDeletionAge: TimeInterval = 60

    /// Deletes, with their history and photos, the posts whose delete was asked for at least
    /// `abandonedDeletionAge` ago, by this device or another. Run at launch and with each window's
    /// `finishDeletions`, so a delete still lands if the app was closed during the window. A request stamped
    /// in this device's future is never swept early.
    static func sweepDeletions(now: Date, in context: ModelContext) throws {
        let cutoff = now.addingTimeInterval(-abandonedDeletionAge)
        let pending = try context.fetch(FetchDescriptor<Post>(predicate: #Predicate { $0.deletionRequestedAt != nil }))
        for post in pending where (post.deletionRequestedAt ?? .distantFuture) <= cutoff {
            context.delete(post)
        }
        try context.save()
    }

    private func log(_ event: PostEvent) {
        events = (events ?? []) + [event]
    }
}
