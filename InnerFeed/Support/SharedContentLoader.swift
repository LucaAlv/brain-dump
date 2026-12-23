import Foundation
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Reads what another app handed the share extension.
///
/// A share extension that uses too much memory is ended, so photos are read one at a time, from files, and
/// only as many as a post holds.
enum SharedContentLoader {
    /// - Parameter contentText: The share's own text; see `SharedContent`.
    static func load(_ providers: [NSItemProvider], contentText: String?) async -> SharedContent {
        var photos: [PreparedPhoto] = []
        var photosOffered = 0
        var photosFailed = 0
        var texts: [String] = []
        var textFailed = false
        var hasHTML = false
        var link: URL?
        var linkFailed = false
        for provider in providers {
            let types = provider.registeredContentTypes
            // Images first: a photo may list its file's URL too.
            if let type = imageType(of: provider) {
                photosOffered += 1
                guard photosOffered <= Post.maxPhotos else { continue }
                if let photo = await photo(from: provider, type: type) {
                    photos.append(photo)
                } else {
                    photosFailed += 1
                }
            } else if let type = types.first(where: { $0.conforms(to: .url) && !$0.conforms(to: .fileURL) }) {
                let shared = await loadItem(from: provider, type: type, operation: "shareLink", read: webURL)
                link = link ?? shared
                if shared == nil { linkFailed = true }
            } else if let type = textType(among: types) {
                let text = await loadItem(from: provider, type: type, operation: "shareText") { string(from: $0, type: type) }
                if let text { texts.append(text) } else { textFailed = true }
            } else if types.contains(where: { $0.conforms(to: .html) }) {
                hasHTML = true
            }
        }
        // HTML beside text that was read is taken for the same passage.
        if hasHTML, texts.isEmpty { textFailed = true }
        return SharedContent(
            photos: photos, photosOffered: photosOffered, photosFailed: photosFailed,
            text: texts.isEmpty ? nil : texts.joined(separator: "\n\n"), textFailed: textFailed,
            link: link, linkFailed: linkFailed, contentText: contentText
        )
    }

    // MARK: photos

    /// How many photos were shared, known before any is read.
    static func photoCount(in providers: [NSItemProvider]) -> Int {
        providers.count { imageType(of: $0) != nil }
    }

    private static func imageType(of provider: NSItemProvider) -> UTType? {
        provider.registeredContentTypes.first { $0.conforms(to: .image) }
    }

    /// The photo from its file, or else from the item itself: some apps share a bare `UIImage`, whose file
    /// isn't an image.
    private static func photo(from provider: NSItemProvider, type: UTType) async -> PreparedPhoto? {
        if let photo = await photoFromFile(of: provider, type: type) { return photo }
        return await loadItem(from: provider, type: type, operation: "sharePhoto", read: preparedPhoto)
    }

    private static func photoFromFile(of provider: NSItemProvider, type: UTType) async -> PreparedPhoto? {
        await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { @Sendable url, _ in
                // Prepared here because the file is gone once this returns.
                continuation.resume(returning: autoreleasepool { url.flatMap(PreparedPhoto.init(fileURL:)) })
            }
        }
    }

    private nonisolated static func preparedPhoto(from item: any NSSecureCoding) -> PreparedPhoto? {
        autoreleasepool {
            if let url = item as? URL { return PreparedPhoto(fileURL: url) }
            if let data = item as? Data { return PreparedPhoto(imageData: data) }
            #if canImport(UIKit)
            if let image = item as? UIImage { return image.jpegData(compressionQuality: 0.95).flatMap(PreparedPhoto.init(imageData:)) }
            #endif
            return nil
        }
    }

    // MARK: links and text

    private nonisolated static func webURL(from item: any NSSecureCoding) -> URL? {
        // `NSURL` reads its own data: on iOS that is an encoded property list, not the address.
        let url = item as? URL ?? (item as? Data).flatMap {
            try? NSURL.object(withItemProviderData: $0, typeIdentifier: UTType.url.identifier) as URL
        }
        guard let url, !url.isFileURL, !url.absoluteString.isEmpty else { return nil }
        return url
    }

    /// The type to read text as: plain if there is one, else rich text, whose words are kept without the
    /// formatting. Not HTML: turning it into text can load what it links to. Not a contact or an event, which
    /// count as text but whose source isn't something to read.
    private static func textType(among types: [UTType]) -> UTType? {
        types.first { $0.conforms(to: .plainText) }
            ?? types.first { richTextFormat(of: $0) != nil }
            ?? types.first { type in
                type.conforms(to: .text) && ![.html, .contact, .calendarEvent].contains(where: type.conforms(to:))
            }
    }

    private nonisolated static func richTextFormat(of type: UTType) -> NSAttributedString.DocumentType? {
        if type.conforms(to: .rtf) { return .rtf }
        if type.conforms(to: .rtfd) || type.conforms(to: .flatRTFD) { return .rtfd }
        return nil
    }

    private nonisolated static func string(from item: any NSSecureCoding, type: UTType) -> String? {
        if let string = item as? String { return string }
        if let words = item as? NSAttributedString { return words.string }
        guard let data = item as? Data ?? (item as? URL).flatMap({ try? Data(contentsOf: $0) }) else { return nil }
        guard let format = richTextFormat(of: type) else { return plainString(from: data, type: type) }
        return try? NSAttributedString(data: data, options: [.documentType: format], documentAttributes: nil).string
    }

    /// UTF-8, or UTF-16 when the data starts with its byte order mark or the type says so. Read as UTF-8,
    /// UTF-16 can come out as letters with invisible characters between them.
    private nonisolated static func plainString(from data: Data, type: UTType) -> String? {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) { return String(data: data, encoding: .utf16) }
        return String(data: data, encoding: type.conforms(to: .utf16PlainText) ? .utf16LittleEndian : .utf8)
    }

    // MARK: any item

    /// The provider's item of this type, turned by `read` into something that can leave the callback. Nil,
    /// and logged, when it can't be loaded or read.
    private static func loadItem<T: Sendable>(
        from provider: NSItemProvider, type: UTType, operation: String,
        read: @escaping @Sendable (any NSSecureCoding) -> T?
    ) async -> T? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { @Sendable item, error in
                let value = item.flatMap(read)
                if value == nil {
                    AppLog.failure(AppLog.save, operation, reason: item == nil ? "loadFailed" : "unreadable", error: error)
                }
                continuation.resume(returning: value)
            }
        }
    }
}
