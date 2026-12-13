import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@Suite("Preparing photos")
struct PreparedPhotoTests {
    @Test func shrinksALargePhotoTo2048PixelsOnItsLongEdgeAsJPEG() throws {
        let photo = try #require(PreparedPhoto(imageData: try TestImages.png(width: 4000, height: 3000)))
        let decoded = try decode(photo.data)
        #expect(decoded.type == UTType.jpeg.identifier)
        #expect(decoded.width == 2048)
        #expect(decoded.height == 1536)
        #expect(photo.pixelWidth == 2048)
        #expect(photo.pixelHeight == 1536)
    }

    @Test func leavesASmallPhotoAtItsOwnSize() throws {
        let photo = try #require(PreparedPhoto(imageData: try TestImages.png(width: 800, height: 1200)))
        let decoded = try decode(photo.data)
        #expect(decoded.width == 800)
        #expect(decoded.height == 1200)
    }

    @Test func rejectsDataThatIsNotAnImage() {
        #expect(PreparedPhoto(imageData: Data("not a photo".utf8)) == nil)
    }

    // Value: protects=two identical photos get separate composer tiles and ids; fails_when=id is derived from data, size or a constant; why_new=ComposerPhotos tests compare ids that would match anyway; seam=none; no_claim=SwiftUI thumbnail identity
    /// The same picture added twice is two photos in the composer, each with its own tile.
    @Test func twoPhotosFromTheSameDataAreToldApart() throws {
        let data = try TestImages.png(width: 4, height: 4)
        let first = try #require(PreparedPhoto(imageData: data))
        let second = try #require(PreparedPhoto(imageData: data))
        #expect(first.id != second.id)
    }

    // MARK: helpers

    func decode(_ data: Data) throws -> (type: String?, width: Int?, height: Int?) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        return (
            CGImageSourceGetType(source) as String?,
            properties?[kCGImagePropertyPixelWidth] as? Int,
            properties?[kCGImagePropertyPixelHeight] as? Int
        )
    }
}
