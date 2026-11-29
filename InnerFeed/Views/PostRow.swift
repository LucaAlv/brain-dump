import SwiftUI

/// A post as it appears in the timeline: text, photos, then time, type and star.
struct PostRow: View {
    let post: Post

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
}
