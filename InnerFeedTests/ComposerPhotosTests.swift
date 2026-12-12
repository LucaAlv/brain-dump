import Foundation
import Testing

/// The composer's photos from the Photos picker and from files or drops, under one cap (`ComposerPhotos`).
@Suite("Composer photos")
struct ComposerPhotosTests {
    var photos = ComposerPhotos()

    /// `count` small distinct photos.
    static func make(_ count: Int) throws -> [PreparedPhoto] {
        let data = try TestImages.png(width: 4, height: 4)
        return try (0..<count).map { _ in try #require(PreparedPhoto(imageData: data)) }
    }

    @Test mutating func addingKeepsWhatFitsAndReportsTheRest() throws {
        let six = try Self.make(6)
        #expect(photos.add(Array(six[0..<3])) == 0)
        #expect(photos.add(Array(six[3..<6])) == 2)
        #expect(photos.all.map(\.id) == six[0..<4].map(\.id))
    }

    /// The room left for the picker after the added photos. The view disables the picker at 0, which
    /// `PhotosPicker` would read as no limit.
    @Test mutating func thePickerGetsTheRoomTheAddedPhotosLeave() throws {
        #expect(photos.pickerLimit == 4)
        _ = photos.add(try Self.make(3))
        #expect(photos.pickerLimit == 1)
        _ = photos.add(try Self.make(1))
        #expect(photos.pickerLimit == 0)
    }

    static func indexed(_ photos: [PreparedPhoto]) -> [(pickerIndex: Int, photo: PreparedPhoto)] {
        photos.enumerated().map { (pickerIndex: $0, photo: $1) }
    }

    @Test mutating func replacingThePickedPhotosKeepsTheAddedOnesAfterThem() throws {
        let file = try Self.make(1)
        let picks = try Self.make(2)
        _ = photos.add(file)
        #expect(photos.replacePicked(Self.indexed(picks)) == 0)
        #expect(photos.all.map(\.id) == (picks + file).map(\.id))
    }

    /// The picker allowed 3 while 1 file was added; a second file came in before the picks loaded.
    @Test mutating func pickedPhotosPastTheCapTrimTheAddedOnesFromTheEnd() throws {
        let files = try Self.make(2)
        let picks = try Self.make(3)
        _ = photos.add(files)
        #expect(photos.replacePicked(Self.indexed(picks)) == 1)
        #expect(photos.all.map(\.id) == (picks + [files[0]]).map(\.id))
        #expect(photos.picked.count + photos.added.count <= Post.maxPhotos)
    }

    /// The picker's limit can shrink while a selection is open.
    @Test mutating func moreThanTheCapFromThePickerKeepsTheFirstFour() throws {
        let five = try Self.make(5)
        _ = photos.replacePicked(Self.indexed(five))
        #expect(photos.all.map(\.id) == five[0..<4].map(\.id))
    }

    @Test mutating func removingSaysWhichSourceThePhotoCameFrom() throws {
        let picks = try Self.make(2)
        let file = try Self.make(1)
        _ = photos.replacePicked(Self.indexed(picks))
        _ = photos.add(file)
        #expect(photos.remove(at: 2) == .added)
        #expect(photos.remove(at: 0) == .picked(pickerIndex: 0))
        #expect(photos.all.map(\.id) == [picks[1].id])
    }

    /// Picker items [A, B, C] where B failed to load: the second tile is C, picker item 2.
    @Test mutating func removingAfterAFailedPickerItemNamesTheRightItem() throws {
        let ac = try Self.make(2)
        _ = photos.replacePicked([(pickerIndex: 0, photo: ac[0]), (pickerIndex: 2, photo: ac[1])])
        #expect(photos.remove(at: 1) == .picked(pickerIndex: 2))
        #expect(photos.all.map(\.id) == [ac[0].id])
    }

    /// Two removals before the picker reloads: the second names C's item as it is after A's went.
    @Test mutating func removingTwiceInARowNamesTheItemsAsTheyAreNow() throws {
        let abc = try Self.make(3)
        _ = photos.replacePicked(Self.indexed(abc))
        #expect(photos.remove(at: 0) == .picked(pickerIndex: 0))
        #expect(photos.remove(at: 1) == .picked(pickerIndex: 1))
        #expect(photos.all.map(\.id) == [abc[1].id])
    }
}
