import Foundation
import SwiftData

/// What another app shared, as the share extension read it, and the rules for making a post of it.
///
/// `text`, `title` and `link` are what the post will hold, trimmed and without repeats, so a preview that
/// shows them shows what gets saved.
nonisolated struct SharedContent: Sendable {
    /// The photos that could be read, in the order they were shared, at most `Post.maxPhotos`.
    let photos: [PreparedPhoto]
    /// How many photos were shared, also past `Post.maxPhotos`.
    let photosOffered: Int
    /// How many of the first `Post.maxPhotos` couldn't be read.
    let photosFailed: Int
    /// Some or all of the shared text couldn't be read.
    let textFailed: Bool
    /// The shared link couldn't be read.
    let linkFailed: Bool
    let text: String?
    /// The linked page's title. It goes on the line above the link.
    let title: String?
    let link: URL?

    /// - Parameter contentText: The share's own text (`NSExtensionItem.attributedContentText`): the page's
    ///   title when a link is shared. Without a link or a text attachment it's the only copy of the text.
    init(photos: [PreparedPhoto] = [], photosOffered: Int = 0, photosFailed: Int = 0,
         text: String? = nil, textFailed: Bool = false, link: URL? = nil, linkFailed: Bool = false,
         contentText: String? = nil) {
        var text = Self.trimmed(text)
        var title = Self.trimmed(contentText)
        var link = link
        var textFailed = textFailed
        if link == nil {
            // The share's own text stands in for text that couldn't be read.
            if text == nil, title != nil { textFailed = false }
            text = text ?? title
            title = nil
        }
        // Shared twice, as text and as a link: the link stays, so its title stays right above it.
        if text == link?.absoluteString { text = nil }
        if Self.words(title) == Self.words(text) || title == link?.absoluteString { title = nil }
        if let shared = link, [text, title].contains(where: { Self.mentions(shared, in: $0) }) {
            // The link stays where the text has it, so its title goes above the text, not below the link.
            text = [title, text].compactMap(\.self).joined(separator: "\n")
            title = nil
            link = nil
        }
        self.photos = photos
        self.photosOffered = photosOffered
        self.photosFailed = photosFailed
        self.textFailed = textFailed
        self.linkFailed = linkFailed
        self.text = text
        self.title = title
        self.link = link
    }

    /// The post's text: the note, a blank line, then what was shared.
    func postText(note: String) -> String {
        let linkLines = [title, link?.absoluteString].compactMap(\.self).joined(separator: "\n")
        return [note, text, linkLines].compactMap(Self.trimmed).joined(separator: "\n\n")
    }

    /// Whether something shared could be read. The note doesn't count: a post of the note alone would make
    /// a failed share look saved.
    var canPost: Bool { !photos.isEmpty || text != nil || link != nil }

    /// Saves one post. Returns false, saving nothing, when nothing shared could be read.
    ///
    /// A save that throws leaves its post pending in the context. So each call uses a context of its own, or
    /// trying again would save two, and that context never autosaves, or SwiftData would save the failed post
    /// after all when the sheet closes.
    @MainActor func save(note: String, now: Date, in container: ModelContainer) throws -> Bool {
        guard canPost else { return false }
        let context = ModelContext(container)
        context.autosaveEnabled = false
        return try Post.create(text: postText(note: note), photos: photos, now: now, in: context) != nil
    }

    /// Nil when there is nothing but space and newlines.
    private static func trimmed(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// The text's words, to compare two texts whatever their spacing and line breaks.
    private static func words(_ text: String?) -> [Substring]? {
        text?.split(whereSeparator: \.isWhitespace)
    }

    /// Whether the text holds this very link, not just a longer one that starts with it.
    private static func mentions(_ link: URL, in text: String?) -> Bool {
        guard let text, text.contains(link.absoluteString),
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        else { return false }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).contains {
            $0.url?.absoluteString == link.absoluteString
        }
    }
}

/// What the share sheet says when something won't be saved.
nonisolated extension SharedContent {
    /// What won't be in the post, or nil when everything will.
    var message: AttributedString? {
        let textMessage: AttributedString? = if !textFailed {
            nil
        } else if text == nil {
            AttributedString(localized: "Couldn't add the text.")
        } else {
            AttributedString(localized: "Couldn't add some of the text.")
        }
        let linkMessage = linkFailed ? AttributedString(localized: "Couldn't add the link.") : nil
        let messages = [photoMessage, textMessage, linkMessage].compactMap(\.self)
        guard var message = messages.first else { return nil }
        for next in messages.dropFirst() { message += " " + next }
        return message
    }

    /// The photos that won't be in the post, or nil when they all will.
    var photoMessage: AttributedString? {
        let max = Post.maxPhotos
        let tooMany = photosOffered > max
        if photosFailed > 0, photos.isEmpty {
            return AttributedString(localized: "Couldn't add ^[\(photosOffered) photo](inflect: true).")
        } else if photosFailed > 0, tooMany {
            return AttributedString(localized: "Only \(max) photos per post. Couldn't add \(photosFailed) of the first \(max), so \(photos.count) will be saved.")
        } else if photosFailed > 0 {
            return AttributedString(localized: "Couldn't add ^[\(photosFailed) photo](inflect: true). The other \(photos.count) will be saved.")
        } else if tooMany {
            return AttributedString(localized: "Only \(max) photos per post. The first \(max) of \(photosOffered) will be saved.")
        }
        return nil
    }

    static var nothingReadable: AttributedString {
        AttributedString(localized: "Couldn't read what you shared. Nothing was saved.")
    }

    static var saveFailed: AttributedString {
        AttributedString(localized: "Couldn't save the post. Tap Post to try again.")
    }

    /// Why the store didn't open (`InnerFeedStore.openForExtension()`).
    static func message(forOpenError error: any Error) -> AttributedString {
        if case InnerFeedStore.ExtensionOpenError.storeNotInGroupYet = error {
            return AttributedString(localized: "Open Inner Feed once, then share again.")
        }
        return AttributedString(localized: "Inner Feed can't save right now. Nothing was saved.")
    }
}
