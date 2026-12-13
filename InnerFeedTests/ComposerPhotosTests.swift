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

    // Value: protects=files added after picks never take a post past 4 photos; fails_when=add's room ignores picked; why_new=add tests only start from no picks; seam=none; no_claim=the view's addFiles prefix
    /// Two picks, then three files: only two fit, and the picker keeps its full limit for re-selecting.
    @Test mutating func addedPhotosCountThePickedOnesTowardTheCap() throws {
        let picks = try Self.make(2)
        let files = try Self.make(3)
        _ = photos.replacePicked(Self.indexed(picks))
        #expect(photos.pickerLimit == 4)
        #expect(photos.add(files) == 1)
        #expect(photos.all.map(\.id) == (picks + files[0..<2]).map(\.id))
        #expect(photos.pickerLimit == 2)
    }

    // Value: protects=removing a middle added photo removes that one; fails_when=remove drops the last added or indexes added by `index`; why_new=existing test removes the only added photo; seam=none; no_claim=picker item removal
    @Test mutating func removingAnAddedPhotoRemovesThatOne() throws {
        let pick = try Self.make(1)
        let files = try Self.make(3)
        _ = photos.replacePicked(Self.indexed(pick))
        _ = photos.add(files)
        #expect(photos.remove(at: 2) == .added)
        #expect(photos.all.map(\.id) == [pick[0].id, files[0].id, files[2].id])
    }

    // MARK: removing while a new selection loads

    /// Until a new picker selection loads, the picked tiles carry the old selection's picker indexes, so
    /// removing one would drop the wrong picker item or run past the end of a shorter selection.
    @Test mutating func aNewPickerSelectionHoldsBackRemovingPickedPhotosUntilItLoads() throws {
        let abc = try Self.make(3)
        _ = photos.replacePicked(Self.indexed(abc))
        #expect(photos.canRemove(at: 2))

        photos.pickerSelectionChanged()
        #expect(!photos.canRemove(at: 0))
        #expect(!photos.canRemove(at: 2))

        _ = photos.replacePicked(Self.indexed([abc[2]]))
        #expect(photos.canRemove(at: 0))
    }

    /// Files and drops never carry picker indexes, so they can go while a selection loads.
    @Test mutating func addedPhotosCanGoWhileANewSelectionLoads() throws {
        let picks = try Self.make(2)
        let file = try Self.make(1)
        _ = photos.replacePicked(Self.indexed(picks))
        _ = photos.add(file)
        photos.pickerSelectionChanged()
        #expect(!photos.canRemove(at: 1))
        #expect(photos.canRemove(at: 2))
    }

    /// Removing a picked photo shortens the picker's items itself; the change that comes back from that
    /// is no new selection, so the next photo can go straight away.
    @Test mutating func removingAPickedPhotoDoesNotHoldBackTheNextRemoval() throws {
        let abc = try Self.make(3)
        _ = photos.replacePicked(Self.indexed(abc))
        #expect(photos.remove(at: 0) == .picked(pickerIndex: 0))
        photos.pickerSelectionChanged()
        #expect(photos.canRemove(at: 0))
        #expect(photos.remove(at: 0) == .picked(pickerIndex: 0))
        photos.pickerSelectionChanged()
        #expect(photos.canRemove(at: 0))

        photos.pickerSelectionChanged()
        #expect(!photos.canRemove(at: 0))
    }
}
