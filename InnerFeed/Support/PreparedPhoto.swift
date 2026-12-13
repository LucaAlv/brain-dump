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
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.maxLongEdge,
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
