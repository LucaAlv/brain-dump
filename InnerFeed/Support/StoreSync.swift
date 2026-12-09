import Foundation
import SwiftData
#if os(macOS)
import Security
#endif

/// Whether the store syncs through CloudKit's private database.
///
/// Our own type rather than SwiftData's `CloudKitDatabase`, which tests can't compare.
nonisolated enum StoreSync: Equatable, Sendable {
    case off
    case cloudKit

    /// Which builds sync:
    /// - **The simulator never does.** An ad-hoc signed simulator build (`/verify`) carries the entitlement,
    ///   but it is for trying things, and its posts would reach the owner's devices.
    /// - **A build without the entitlement can't.** CloudKit traps when it's asked for a container the app
    ///   isn't entitled to, so an unsigned Mac build (`CODE_SIGNING_ALLOWED=NO`) would crash at launch.
    /// - **Every other build does, Debug included:** the builds installed from Xcode are the ones in use.
    static func choose(isSimulator: Bool, isEntitled: Bool) -> StoreSync {
        !isSimulator && isEntitled ? .cloudKit : .off
    }

    /// This build's choice.
    static var current: StoreSync {
        #if targetEnvironment(simulator)
        choose(isSimulator: true, isEntitled: isEntitled)
        #else
        choose(isSimulator: false, isEntitled: isEntitled)
        #endif
    }

    /// Whether this process is signed for the container. Checked at runtime on the Mac, where a build may be
    /// unsigned; on iPhone every device build is signed.
    static var isEntitled: Bool {
        #if os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        let containers = SecTaskCopyValueForEntitlement(
            task, "com.apple.developer.icloud-container-identifiers" as CFString, nil
        )
        return (containers as? [String])?.contains(containerID) == true
        #else
        true
        #endif
    }

    /// Also in `InnerFeed.entitlements`. Never change it: the data stays in the container it was synced to.
    static let containerID = "iCloud.de.lucaveh.InnerFeed"

    /// The one place that maps the choice to SwiftData's setting. Never leave a configuration on SwiftData's
    /// default, `.automatic`, which syncs as soon as the process has the entitlement: tests and previews too.
    var cloudKitDatabase: ModelConfiguration.CloudKitDatabase {
        switch self {
        case .off: .none
        case .cloudKit: .private(Self.containerID)
        }
    }
}

