import SwiftUI

/// A post as it appears in the timeline: text, photos, then time, type and star.
struct PostRow: View {
    let post: Post
    #if os(macOS)
    @Environment(\.backgroundProminence) private var prominence
    #endif

    #if os(macOS)
    /// The Mac's compact row: up to 3 lines of text, the first photo with a count of the rest, then time,
    /// type and star. One VoiceOver element.
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10) {
                if !post.text.isEmpty {
                    Text(post.text)
                        .lineLimit(MacLayout.rowLineLimit)
                }
                Spacer(minLength: 0)
                if let first = post.photos.first {
                    // Only the first photo's data is read, so a long list doesn't load every attachment.
                    PhotoTile(
                        image: Thumbnail.image(for: first.imageData, key: first.id.uuidString, maxPixelSize: 144),
                        side: MacLayout.rowThumbnail
                    )
                    .overlay(alignment: .bottomTrailing) {
                        if post.photos.count > 1 {
                            Text("+\(post.photos.count - 1)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(.black.opacity(0.55), in: .capsule)
                                .padding(3)
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Text(post.createdAt, format: .dateTime.hour().minute())
                if post.kind != .untyped {
                    HStack(spacing: 3) {
                        Image(systemName: post.kind.symbol)
                        Text(post.kind.label)
                    }
                    // On a selected row the accent is behind it: take the selection's foreground.
                    .foregroundStyle(isSelected ? AnyShapeStyle(.secondary) : AnyShapeStyle(post.kind.tint))
                }
                Spacer(minLength: 0)
                if post.isStarred {
                    Image(systemName: "star.fill")
                        .foregroundStyle(isSelected ? AnyShapeStyle(.primary) : AnyShapeStyle(.yellow))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var isSelected: Bool { prominence == .increased }

    private var accessibilityText: String {
        var parts: [String] = []
        if post.kind != .untyped { parts.append(post.kind.label) }
        if post.isStarred { parts.append("Starred") }
        parts.append(post.createdAt.formatted(date: .omitted, time: .shortened))
        if !post.text.isEmpty { parts.append(post.text) }
        let photos = post.attachments?.count ?? 0
        if photos > 0 { parts.append(String(AttributedString(localized: "^[\(photos) photo](inflect: true)").characters)) }
        return parts.joined(separator: ", ")
    }
    #else
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !post.text.isEmpty {
                Text(post.text)
                    .font(.body)
                    .lineLimit(10)
            }
            if !post.photos.isEmpty {
                HStack(spacing: 6) {
                    ForEach(post.photos) { photo in
                        PhotoTile(image: Thumbnail.image(for: photo.imageData, key: photo.id.uuidString, maxPixelSize: 240))
                    }
                }
            }
            HStack(spacing: 8) {
                Text(post.createdAt, format: .dateTime.hour().minute())
                if post.kind != .untyped {
                    // Not a Label: inside a list row, a Label pads its icon into a column and moves the separator.
                    HStack(spacing: 3) {
                        Image(systemName: post.kind.symbol)
                        Text(post.kind.label)
                    }
                    .foregroundStyle(post.kind.tint)
                }
                Spacer(minLength: 0)
                if post.isStarred {
                    Image(systemName: "star.fill")
                        .foregroundStyle(.yellow)
                        .accessibilityLabel("Starred")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
    }
    #endif
}
