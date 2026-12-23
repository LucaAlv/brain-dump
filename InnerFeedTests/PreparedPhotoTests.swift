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

    // MARK: from a file, in the share extension's memory limit

    /// The stored size on both the photo and its JPEG, for a camera photo of this size read from a file.
    func sizeFromFile(width: Int, height: Int, orientation: CGImagePropertyOrientation = .up) throws -> [Int?] {
        try withFile(try TestImages.jpeg(width: width, height: height, orientation: orientation)) { url in
            let photo = try #require(PreparedPhoto(fileURL: url))
            let decoded = try decode(photo.data)
            #expect(decoded.type == UTType.jpeg.identifier)
            #expect([photo.pixelWidth, photo.pixelHeight] == [decoded.width, decoded.height])
            return [decoded.width, decoded.height]
        }
    }

    func withFile<T>(_ data: Data, _ body: (URL) throws -> T) throws -> T {
        let url = FileManager.default.temporaryDirectory.appending(path: "PreparedPhotoTests-\(UUID().uuidString)")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        return try body(url)
    }

    /// Exactly half needs no full-size decode, and is close enough to 2048.
    @Test func a12MegapixelFileIsHalved() throws {
        #expect(try sizeFromFile(width: 4032, height: 3024) == [2016, 1512])
    }

    @Test func a48MegapixelFileIsQuartered() throws {
        #expect(try sizeFromFile(width: 8064, height: 6048) == [2016, 1512])
    }

    /// Half of a 24-megapixel photo is too large and a quarter too small, so it is shrunk to the limit.
    @Test func aFileWithNoCloseFractionIsShrunkToTheLimit() throws {
        #expect(try sizeFromFile(width: 5712, height: 4284) == [2048, 1536])
    }

    @Test func aSmallFileKeepsItsSize() throws {
        #expect(try sizeFromFile(width: 800, height: 1200) == [800, 1200])
    }

    @Test func aFileTakenInPortraitComesOutUpright() throws {
        #expect(try sizeFromFile(width: 4032, height: 3024, orientation: .right) == [1512, 2016])
    }

    @Test func rejectsAFileThatIsNotAnImage() throws {
        #expect(try withFile(Data("not a photo".utf8)) { PreparedPhoto(fileURL: $0) == nil })
        #expect(PreparedPhoto(fileURL: URL(filePath: "/nowhere/photo.jpg")) == nil)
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
