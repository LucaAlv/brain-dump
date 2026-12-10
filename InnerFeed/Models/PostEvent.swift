import Foundation
import SwiftData

enum PostEventKind: String, Sendable {
    case created
    case edited
    case retyped
    case starred
}

/// One thing that happened to a post. The history behind belief history (M3) and the feed's weights.
@Model
final class PostEvent {
    var id: UUID = UUID()
    var date: Date = Date.distantPast
    var kindRaw: String = PostEventKind.created.rawValue
    /// For `edited`: the wording before the edit.
    var previousText: String?
    /// For `edited`: the wording the edit saved, kept even when iCloud keeps another device's edit as the
    /// post's text. For `retyped`: the new type's raw value. For `starred`: "true" or "false".
    var newValue: String?
    var post: Post?

    init(_ kind: PostEventKind, date: Date, previousText: String? = nil, newValue: String? = nil) {
        kindRaw = kind.rawValue
        self.date = date
        self.previousText = previousText
        self.newValue = newValue
    }

    var kind: PostEventKind { PostEventKind(rawValue: kindRaw) ?? .created }
}
