import Foundation

/// The composer's photos from two sources under one cap of `Post.maxPhotos`: `picked`, the Photos picker's
/// selection, replaced whole whenever it changes, and `added`, files and drops (Mac only), appended.
struct ComposerPhotos {
    /// Where a removed photo came from: a picker item for the view to drop, or an added photo, already gone.
    enum Removal: Equatable {
        case picked(pickerIndex: Int)
        case added
    }

    /// Each picked photo with the index of its picker item, which differs once an earlier item fails to load.
    private(set) var picked: [(pickerIndex: Int, photo: PreparedPhoto)] = []
    private(set) var added: [PreparedPhoto] = []

    init() {}

    /// The post's photos: picked, then added. Never more than `Post.maxPhotos`.
    var all: [PreparedPhoto] { picked.map(\.photo) + added }

    /// How many photos the picker may select: the room left after `added`.
    var pickerLimit: Int { max(0, Post.maxPhotos - added.count) }

    /// Takes a new picker selection, keeping `added`. Photos past the cap are trimmed from the end of
    /// `added`, never from `picked`, which must keep matching the picker's items. Returns how many it trimmed.
    mutating func replacePicked(_ photos: [(pickerIndex: Int, photo: PreparedPhoto)]) -> Int {
        picked = Array(photos.prefix(Post.maxPhotos))
        let overflow = min(added.count, max(0, picked.count + added.count - Post.maxPhotos))
        added.removeLast(overflow)
        return overflow
    }

    /// Removes the photo at `index` in `all` and says where it came from. A picked photo goes from `picked`
    /// now, and the picker items above it move down one, so `picked` matches the items before they reload.
    mutating func remove(at index: Int) -> Removal {
        guard index < picked.count else {
            added.remove(at: index - picked.count)
            return .added
        }
        let removed = picked.remove(at: index).pickerIndex
        picked = picked.map { (pickerIndex: $0.pickerIndex > removed ? $0.pickerIndex - 1 : $0.pickerIndex, photo: $0.photo) }
        return .picked(pickerIndex: removed)
    }

    /// Adds files or dropped images, keeping only what fits. Returns how many it dropped.
    mutating func add(_ photos: [PreparedPhoto]) -> Int {
        let room = max(0, Post.maxPhotos - picked.count - added.count)
        added += photos.prefix(room)
        return photos.count - min(room, photos.count)
    }
}
