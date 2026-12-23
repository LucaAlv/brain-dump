import Foundation
import SwiftData

/// Deletes that no device finished. Only the install that asked for a delete carries it out by itself; if it
/// never comes back, the post stays hidden and stored on every device. Unfinished Deletes lists these posts,
/// and the person decides.
extension Post {
    /// Posts waiting to be deleted, stranded or not.
    static let hiddenPredicate = #Predicate<Post> { $0.deletionRequestedAt != nil }

    /// Those of the `hidden` posts whose delete request is more than `strandedAfter` away from `now`,
    /// whichever install asked, latest request first. A request that far in the future counts too: the
    /// asking device's clock was wrong, and no sweep takes it before that date.
    static func stranded(_ hidden: [Post], now: Date) -> [Post] {
        hidden
            .filter { $0.isStranded(now: now) }
            .sorted { ($0.deletionRequestedAt ?? .distantPast) > ($1.deletionRequestedAt ?? .distantPast) }
    }

    /// Deletes the post with this id, with its history and photos, if it is still stranded. Returns false if
    /// it is gone, was undone, or was deleted again since: a new request has its own undo window.
    @discardableResult
    static func deleteStranded(_ id: UUID, now: Date, in context: ModelContext) throws -> Bool {
        try withStranded(id, now: now, in: context) { post, own in
            own.delete(post)
            return true
        } ?? false
    }

    /// Brings the post with this id back as a fresh copy, with new ids for it, its history and its photos, and
    /// deletes the old record in the same save. Clearing the request instead could lose the post: the asking
    /// device may delete the old record when it returns, before it hears of the restore. That delete can't
    /// reach the copy. The children are copied, not moved, because it takes those it knows along.
    /// Returns the copy's id, or nil in the cases where `deleteStranded` returns false. Throws `StillArriving`,
    /// changing nothing, while part of the post is visibly missing.
    @discardableResult
    static func restoreStranded(_ id: UUID, now: Date, in context: ModelContext) throws -> UUID? {
        try withStranded(id, now: now, in: context) { post, own in
            guard post.hasFullyArrived else { throw StillArriving() }
            let copy = Post(copying: post)
            own.insert(copy)
            copy.events = (post.events ?? []).map(PostEvent.init(copying:))
            copy.attachments = (post.attachments ?? []).map(Attachment.init(copying:))
            own.delete(post)
            return copy.id
        }
    }

    /// Part of the post hasn't arrived from iCloud. Deleting the old record now would destroy the whole one
    /// that another device or iCloud still has.
    struct StillArriving: Error {}

    /// Whether nothing of the post is visibly missing: it has the event that starts every history, text or a
    /// photo, and the data of each photo. It can't tell when a whole photo or event record hasn't arrived.
    /// Reads the photos' data.
    var hasFullyArrived: Bool {
        // By raw value: `kind` reads a kind this version doesn't know as `created`.
        (events ?? []).contains { $0.kindRaw == PostEventKind.created.rawValue }
            && (!text.isEmpty || !photos.isEmpty)
            && photos.allSatisfy { $0.imageData != nil }
    }

    /// Everything but the id, the delete request and the children. A new attribute on a model must be added to
    /// its copy here or in `Attachment`; a test compares the schema with what the copies handle.
    private convenience init(copying post: Post) {
        self.init(text: post.text, now: post.createdAt)
        updatedAt = post.updatedAt
        kindRaw = post.kindRaw
        isStarred = post.isStarred
    }

    /// Runs `change` on the post with this id, if it is still stranded, and saves once. It works in a context
    /// of its own, dropped if anything throws, so a failed save leaves the store and `context`, with any
    /// unsaved change in it, as they were.
    private static func withStranded<Result>(
        _ id: UUID, now: Date, in context: ModelContext, change: (Post, ModelContext) throws -> Result
    ) throws -> Result? {
        let own = ModelContext(context.container)
        own.autosaveEnabled = false
        guard let post = try withID(id, in: own), post.isStranded(now: now) else { return nil }
        let result = try change(post, own)
        try own.save()
        return result
    }

    private func isStranded(now: Date) -> Bool {
        guard let deletionRequestedAt else { return false }
        return abs(now.timeIntervalSince(deletionRequestedAt)) > Self.strandedAfter
    }
}

private extension PostEvent {
    convenience init(copying event: PostEvent) {
        self.init(.created, date: event.date, previousText: event.previousText, newValue: event.newValue)
        // The raw value, so a kind a newer version logged survives.
        kindRaw = event.kindRaw
    }
}
