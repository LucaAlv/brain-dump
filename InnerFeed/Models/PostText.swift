import Foundation
import SwiftData

extension Post {
    /// Saves `text` as a new post, trimmed. Returns whether anything was posted: false, with nothing saved,
    /// when the text is empty or only whitespace.
    static func postText(_ text: String, now: Date, in context: ModelContext) throws -> Bool {
        try create(text: text, now: now, in: context) != nil
    }
}
