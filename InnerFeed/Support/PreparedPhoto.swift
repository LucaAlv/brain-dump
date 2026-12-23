import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// A photo ready to store: a JPEG at most `maxLongEdge` pixels on its long edge, upright.
/// ImageIO only, so it works the same on iOS and macOS. Nonisolated so photos are prepared off the main actor.
nonisolated struct PreparedPhoto: Sendable {
    static let maxLongEdge = 2048

    /// Tells photos apart in the composer, so two of the same size never share a thumbnail.
    let id = UUID()
    let data: Data
    let pixelWidth: Int
    let pixelHeight: Int

    /// Returns nil when the data isn't an image ImageIO can read.
    init?(imageData: Data) {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil) else { return nil }
        self.init(source, longEdge: Self.maxLongEdge)
    }

    /// For the share extension, which iOS ends if it uses too much memory. Returns nil when the file isn't an
    /// image ImageIO can read.
    ///
    /// Takes about a third of the memory for a 12- or 48-megapixel JPEG, which it stores at 2016 pixels
    /// instead of 2048: ImageIO decodes a JPEG straight to an exact half, quarter or eighth of its size, but
    /// any other size from a larger bitmap that it holds twice.
    init?(fileURL: URL) {
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil) else { return nil }
        self.init(source, longEdge: Self.fractionNearLimit(of: source) ?? Self.maxLongEdge)
    }

    /// The exact half, quarter or eighth of the image's long edge that is at most `maxLongEdge` and no more
    /// than an eighth under it, or nil if there is none.
    private static func fractionNearLimit(of source: CGImageSource) -> Int? {
        guard let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        let longEdge = max(width, height)
        return [2, 4, 8].filter { longEdge.isMultiple(of: $0) }.map { longEdge / $0 }
            .first { (maxLongEdge * 7 / 8...maxLongEdge).contains($0) }
    }

    private init?(_ source: CGImageSource, longEdge: Int) {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longEdge,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }

        data = output as Data
        pixelWidth = image.width
        pixelHeight = image.height
    }
}
