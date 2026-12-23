import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

enum TestImages {
    /// A solid-colour PNG of the given size, standing in for a photo from the picker.
    static func png(width: Int, height: Int) throws -> Data {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: 0.4, green: 0.3, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// A solid-colour JPEG of the given stored size, as a camera writes it: `orientation` says how to turn it
    /// upright (6 is a photo taken in portrait).
    static func jpeg(width: Int, height: Int, orientation: CGImagePropertyOrientation = .up) throws -> Data {
        let source = try #require(CGImageSourceCreateWithData(try png(width: width, height: height) as CFData, nil))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        let properties = [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary
        CGImageDestinationAddImageFromSource(destination, source, 0, properties)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// A photo of random pixels. JPEG can't compress noise, so it is large enough for SwiftData to store it
    /// outside the database, as it does with real photos.
    static func noisyPhoto(width: Int, height: Int) throws -> PreparedPhoto {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        arc4random_buf(context.data, context.bytesPerRow * height)
        let image = try #require(context.makeImage())
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return try #require(PreparedPhoto(imageData: data as Data))
    }
}
