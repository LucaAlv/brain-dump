import ImageIO
import SwiftUI

/// Decodes stored photo data into small images for display, cached by key.
@MainActor
enum Thumbnail {
    private static let cache = NSCache<NSString, CGImage>()

    static func image(for data: Data?, key: String, maxPixelSize: Int) -> CGImage? {
        let cacheKey = "\(key)-\(maxPixelSize)" as NSString
        if let cached = cache.object(forKey: cacheKey) { return cached }
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        cache.setObject(image, forKey: cacheKey)
        return image
    }
}

/// A square photo tile.
struct PhotoTile: View {
    let image: CGImage?
    var side: CGFloat = 72

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle().fill(.quaternary)
            }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: 10))
    }
}
