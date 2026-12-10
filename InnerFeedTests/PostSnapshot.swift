import Foundation
import SwiftData

/// Everything a post holds, including its history and photo bytes, so two stores can be compared.
struct PostSnapshot: Equatable {
    struct Event: Equatable {
        let kind: String
        let date: Date
        let previousText: String?
        let newValue: String?
    }

    struct Photo: Equatable {
        let order: Int
        let pixelWidth: Int
        let pixelHeight: Int
        let data: Data?
    }

    let id: UUID
    let createdAt: Date
    let updatedAt: Date
    let text: String
    let kind: String
    let isStarred: Bool
    let deletionRequestedAt: Date?
    let deletionRequestedBy: String?
    let history: [Event]
    let photos: [Photo]

    init(_ post: Post) {
        id = post.id
        createdAt = post.createdAt
        updatedAt = post.updatedAt
        text = post.text
        kind = post.kindRaw
        isStarred = post.isStarred
        deletionRequestedAt = post.deletionRequestedAt
        deletionRequestedBy = post.deletionRequestedBy
        history = post.history.map { Event(kind: $0.kindRaw, date: $0.date, previousText: $0.previousText, newValue: $0.newValue) }
        photos = post.photos.map {
            Photo(order: $0.order, pixelWidth: $0.pixelWidth, pixelHeight: $0.pixelHeight, data: $0.imageData)
        }
    }

    /// Every post in the store, including those waiting to be deleted, oldest first.
    static func all(in container: ModelContainer) throws -> [PostSnapshot] {
        let context = ModelContext(container)
        let posts = try context.fetch(FetchDescriptor<Post>(sortBy: [SortDescriptor(\.createdAt)]))
        return withExtendedLifetime(context) { posts.map(PostSnapshot.init) }
    }
}
