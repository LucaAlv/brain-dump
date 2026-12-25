import Foundation
import SwiftData

/// A photo on a post. The image lives outside the database, so CloudKit can sync it as an asset (M2).
@Model
final class Attachment {
    var id: UUID = UUID()
    @Attribute(.externalStorage) var imageData: Data?
    var pixelWidth: Int = 0
    var pixelHeight: Int = 0
    /// Position among the post's photos, from 0.
    var order: Int = 0
    var post: Post?

    init(_ photo: PreparedPhoto, order: Int) {
        imageData = photo.data
        pixelWidth = photo.pixelWidth
        pixelHeight = photo.pixelHeight
        self.order = order
    }

    /// A new record with the same stored bytes, never re-encoded, and the same size and place.
    init(copying photo: Attachment) {
        imageData = photo.imageData
        pixelWidth = photo.pixelWidth
        pixelHeight = photo.pixelHeight
        order = photo.order
    }
}
