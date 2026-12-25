import Foundation
import Testing
import UniformTypeIdentifiers
#if canImport(UIKit)
import UIKit
#endif

/// Reading what another app hands the share extension. The item providers are built by hand, registered the
/// ways sharing apps register them.
@Suite("Loading shared content")
struct SharedContentLoaderTests {
    /// A photo as Photos shares it: a file of one image type.
    func photo(width: Int, height: Int = 8) throws -> NSItemProvider {
        provider(try TestImages.jpeg(width: width, height: height), as: .jpeg)
    }

    func provider(_ data: Data, as type: UTType) -> NSItemProvider {
        let provider = NSItemProvider()
        add(data, as: type, to: provider)
        return provider
    }

    func add(_ data: Data, as type: UTType, to provider: NSItemProvider) {
        provider.registerDataRepresentation(for: type) { completion in
            completion(data, nil)
            return nil
        }
    }

    // MARK: photos

    @Test func aPhotoIsReadAndPrepared() async throws {
        let shared = await SharedContentLoader.load([try photo(width: 4032, height: 3024)], contentText: nil)
        #expect(shared.photos.map(\.pixelWidth) == [2016])
        #expect(shared.photosOffered == 1)
        #expect(shared.photosFailed == 0)
        #expect(shared.text == nil)
        #expect(shared.link == nil)
    }

    /// A file URL is a kind of URL, but it is the photo's own file, not a link.
    #if canImport(UIKit)
    /// What the screenshot editor shares: the image object itself, with no file behind it.
    @Test func anImageObjectIsReadAsAPhoto() async throws {
        let image = try #require(UIImage(data: try TestImages.noisyPhoto(width: 1200, height: 900).data))
        let content = await SharedContentLoader.load(
            [NSItemProvider(item: image, typeIdentifier: UTType.image.identifier)], contentText: nil
        )
        #expect(content.photos.map(\.pixelWidth) == [1200])
        #expect(content.photos.map(\.pixelHeight) == [900])
    }
    #endif

    @Test func aPhotoThatAlsoListsAFileURLIsNotALink() async throws {
        let provider = try photo(width: 16)
        add(URL(filePath: "/tmp/IMG_1.jpeg").dataRepresentation, as: .fileURL, to: provider)
        let shared = await SharedContentLoader.load([provider], contentText: nil)
        #expect(shared.photos.count == 1)
        #expect(shared.link == nil)
        #expect(shared.postText(note: "") == "")
    }

    @Test func onlyTheFirstFourPhotosAreReadInOrder() async throws {
        let providers = try [11, 12, 13, 14, 15].map { try photo(width: $0) }
        let shared = await SharedContentLoader.load(providers, contentText: nil)
        #expect(shared.photos.map(\.pixelWidth) == [11, 12, 13, 14])
        #expect(shared.photosOffered == 5)
        #expect(shared.photosFailed == 0)
    }

    @Test func anUnreadablePhotoIsCountedAndTheOthersKept() async throws {
        let broken = provider(Data("not a photo".utf8), as: .jpeg)
        let shared = await SharedContentLoader.load([try photo(width: 11), broken, try photo(width: 13)], contentText: nil)
        #expect(shared.photos.map(\.pixelWidth) == [11, 13])
        #expect(shared.photosOffered == 3)
        #expect(shared.photosFailed == 1)
        #expect(shared.canPost)
    }

    // MARK: links and text

    @Test func aWebPageIsALinkWithItsTitle() async throws {
        let provider = NSItemProvider(object: URL(string: "https://example.com/page")! as NSURL)
        let shared = await SharedContentLoader.load([provider], contentText: "A page")
        #expect(shared.link == URL(string: "https://example.com/page"))
        #expect(shared.title == "A page")
        #expect(shared.text == nil)
    }

    /// The three ways an app can register a link: as an object, whose data iOS encodes in a format of its
    /// own (the test above), as an item, and as the bytes of the address.
    @Test func aLinkIsReadHoweverItIsRegistered() async throws {
        let link = URL(string: "https://example.com/page?q=1")!
        let item = NSItemProvider(item: link as NSURL, typeIdentifier: UTType.url.identifier)
        #expect(await SharedContentLoader.load([item], contentText: nil).link == link)
        let bytes = provider(link.dataRepresentation, as: .url)
        #expect(await SharedContentLoader.load([bytes], contentText: nil).link == link)
    }

    @Test func aPassageIsText() async throws {
        let shared = await SharedContentLoader.load([NSItemProvider(object: "A passage, naïve." as NSString)], contentText: nil)
        #expect(shared.text == "A passage, naïve.")
        #expect(shared.link == nil)
    }

    /// Bold and fonts are dropped; the words are kept.
    @Test func richTextWithNoPlainVersionKeepsItsWords() async throws {
        let rtf = Data(#"{\rtf1\ansi A \b bold\b0  passage.}"#.utf8)
        let shared = await SharedContentLoader.load([provider(rtf, as: .rtf)], contentText: nil)
        #expect(shared.text == "A bold passage.")
    }

    /// A place can come as its name, its link and a contact card; the card's source is not text to keep.
    @Test func aContactCardBesideTextAndALinkIsLeftOut() async throws {
        let card = provider(Data("BEGIN:VCARD\nVERSION:3.0\nFN:Café\nEND:VCARD".utf8), as: .vCard)
        let link = NSItemProvider(object: URL(string: "https://example.com/cafe")! as NSURL)
        let shared = await SharedContentLoader.load([NSItemProvider(object: "Café" as NSString), card, link], contentText: nil)
        #expect(shared.postText(note: "") == "Café\n\nhttps://example.com/cafe")
    }

    @Test(arguments: [UTType.vCard, UTType("com.apple.ical.ics")!])
    func aContactOrAnEventAloneCannotBePosted(_ type: UTType) async throws {
        let shared = await SharedContentLoader.load([provider(Data("BEGIN:VCARD\nEND:VCARD".utf8), as: type)], contentText: nil)
        #expect(!shared.canPost)
    }

    /// Text can come as UTF-16: with a mark for its byte order, as in a file, or without, in the device's own.
    @Test func textInUTF16KeepsItsWords() async throws {
        let marked = try #require("Büro, naïve".data(using: .utf16))
        let bare = try #require("Büro, naïve".data(using: .utf16LittleEndian))
        #expect(await SharedContentLoader.load([provider(marked, as: .plainText)], contentText: nil).text == "Büro, naïve")
        #expect(await SharedContentLoader.load([provider(bare, as: .utf16PlainText)], contentText: nil).text == "Büro, naïve")
    }

    @Test func unreadableTextBesideAReadablePartIsReported() async throws {
        let broken = provider(Data([0xC3, 0x28]), as: .utf8PlainText)
        let good = NSItemProvider(object: "A passage." as NSString)
        let some = await SharedContentLoader.load([good, broken], contentText: nil)
        #expect(some.text == "A passage.")
        #expect(some.textFailed)
        let html = provider(Data("<p>A passage.</p>".utf8), as: .html)
        #expect(await SharedContentLoader.load([html, try photo(width: 11)], contentText: nil).textFailed)
        #expect(await !SharedContentLoader.load([html, good], contentText: nil).textFailed)
    }

    @Test func anUnreadableLinkBesideAReadablePartIsReported() async throws {
        let shared = await SharedContentLoader.load(
            [NSItemProvider(object: "A passage." as NSString), provider(Data(), as: .url)], contentText: nil
        )
        #expect(shared.text == "A passage.")
        #expect(shared.linkFailed)
    }

    @Test func aFileURLAloneIsNotALink() async throws {
        let file = NSItemProvider()
        add(URL(filePath: "/tmp/notes.bin").dataRepresentation, as: .fileURL, to: file)
        let shared = await SharedContentLoader.load([file], contentText: nil)
        #expect(!shared.canPost)
    }
}
