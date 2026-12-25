import SwiftUI

/// The Mac window's sizes, in points, in one place so tuning them is a one-file edit.
enum MacLayout {
    static let windowSize = CGSize(width: 960, height: 680)
    static let minWindowSize = CGSize(width: 760, height: 480)
    static let listWidth: (min: CGFloat, ideal: CGFloat, max: CGFloat) = (300, 360, 480)
    static let detailMaxWidth: CGFloat = 680
    static let detailPadding: CGFloat = 24
    static let detailPhotoMaxHeight: CGFloat = 480
    /// Sharp at `detailMaxWidth` on a Retina display.
    static let detailPhotoPixels = 1400
    static let rowThumbnail: CGFloat = 48
    static let rowLineLimit = 3
    static let composerMinSize = CGSize(width: 520, height: 360)
    static let unfinishedDeletesMinSize = CGSize(width: 520, height: 480)
    /// How long the window stays blank before it says the store is still opening.
    static let loadingDelay: Duration = .milliseconds(500)
}

/// Where keyboard focus is in the Mac window: the timeline list or the selected post's text.
enum MacFocus: Hashable {
    case list, editor
}
