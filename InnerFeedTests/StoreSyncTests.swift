import CoreData
import Foundation
import SwiftData
import Testing

/// Which builds sync through CloudKit, and what sync needs of the schema and the project. Breaking one of
/// these crashes a signed build at launch or leaves it silently local; tests and simulators never sync.
@Suite("Store sync")
struct StoreSyncTests {
    /// The simulator never syncs, even though an ad-hoc signed simulator build carries the entitlement.
    @Test func aSimulatorNeverSyncs() {
        #expect(StoreSync.choose(isSimulator: true, isEntitled: true) == .off)
        #expect(StoreSync.choose(isSimulator: true, isEntitled: false) == .off)
    }

    /// Every iPhone build and a signed Mac build sync, Debug included: those are the builds in use.
    @Test func anEntitledBuildSyncs() {
        #expect(StoreSync.choose(isSimulator: false, isEntitled: true) == .cloudKit)
    }

    /// An unsigned Mac build (`CODE_SIGNING_ALLOWED=NO`) has no entitlement, and CloudKit would trap.
    @Test func aBuildWithoutTheEntitlementStaysLocal() {
        #expect(StoreSync.choose(isSimulator: false, isEntitled: false) == .off)
    }

    /// The test process is unsigned on the Mac and runs in the simulator on iOS, so it never syncs.
    #if os(macOS) || targetEnvironment(simulator)
    @Test func theTestProcessStaysLocal() {
        #if os(macOS)
        #expect(!StoreSync.isEntitled)
        #endif
        #expect(StoreSync.current == .off)
    }
    #endif

    // MARK: schema

    /// CloudKit refuses a store that breaks these, with a crash or a failed setup at launch in the builds
    /// that sync, which tests and simulators never are.
    @Test func theSchemaFollowsCloudKitsRules() throws {
        let model = try #require(NSManagedObjectModel.makeManagedObjectModel(for: InnerFeedStore.models))
        #expect(model.entities.count == InnerFeedStore.models.count)
        #expect(InnerFeedStore.schema.entities.count == InnerFeedStore.models.count)
        for entity in model.entities {
            let name = entity.name ?? "?"
            #expect(entity.uniquenessConstraints.isEmpty, "\(name) has a unique constraint")
            for (key, attribute) in entity.attributesByName {
                #expect(attribute.isOptional || attribute.defaultValue != nil, "\(name).\(key) needs a default")
            }
            for (key, relationship) in entity.relationshipsByName {
                #expect(relationship.isOptional, "\(name).\(key) must be optional")
                #expect(relationship.inverseRelationship != nil, "\(name).\(key) needs an inverse")
                #expect(relationship.deleteRule != .denyDeleteRule, "\(name).\(key) must not deny deletes")
                #expect(!relationship.isOrdered, "\(name).\(key) must not be ordered")
            }
        }
    }

    // MARK: SwiftData's setting

    /// SwiftData's setting isn't `Equatable`. Its description tells `.none` from the default `.automatic`,
    /// which syncs as soon as the app has the entitlement and also names no container until it does.
    func staysLocal(_ configuration: ModelConfiguration?) -> Bool {
        configuration?.cloudKitContainerIdentifier == nil
            && configuration.map { String(describing: $0.cloudKitDatabase) }
            == String(describing: ModelConfiguration.CloudKitDatabase.none)
    }

    let storeURL = FileManager.default.temporaryDirectory.appending(path: "StoreSyncTests-\(UUID().uuidString)/InnerFeed.store")

    @Test func aSyncingStoreUsesTheAppsContainer() {
        let configuration = InnerFeedStore.configuration(at: storeURL, sync: .cloudKit)
        #expect(configuration.cloudKitContainerIdentifier == StoreSync.containerID)
        #expect(configuration.url == storeURL)
    }

    @Test func aStoreWithSyncOffStaysLocal() {
        let configuration = InnerFeedStore.configuration(at: storeURL, sync: .off)
        #expect(staysLocal(configuration))
        #expect(configuration.url == storeURL)
    }

    /// Previews run with the app's entitlements, so the default would sync them.
    @Test func theInMemoryStoreStaysLocal() throws {
        let configuration = try InnerFeedStore.inMemoryContainer().configurations.first
        #expect(configuration?.isStoredInMemoryOnly == true)
        #expect(staysLocal(configuration))
    }

    /// The opener for tests and extensions never syncs; only the app's `open(at:sync:)` may.
    @Test func theLocalOpenerStaysLocal() throws {
        defer { try? FileManager.default.removeItem(at: storeURL.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        #expect(staysLocal(try InnerFeedStore.container(at: storeURL).configurations.first))
    }

    // MARK: project

    #if os(macOS) || targetEnvironment(simulator)
    /// Generated from `project.yml` by `xcodegen generate`, which runs before every test run.
    func appPropertyList(_ name: String) throws -> [String: Any] {
        let file = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "InnerFeed/\(name)")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil)
        return try #require(plist as? [String: Any])
    }

    /// A container the app isn't signed for traps on the iPhone and leaves the Mac local. Without the push
    /// entitlement (one key per platform) changes only arrive when the app comes to the front.
    @Test func theEntitlementsAllowSync() throws {
        let entitlements = try appPropertyList("InnerFeed.entitlements")
        #expect(entitlements["com.apple.developer.icloud-container-identifiers"] as? [String] == [StoreSync.containerID])
        #expect(entitlements["com.apple.developer.icloud-services"] as? [String] == ["CloudKit"])
        #expect(entitlements["aps-environment"] as? String == "development")
        #expect(entitlements["com.apple.developer.aps-environment"] as? String == "development")
        #expect(entitlements["com.apple.security.application-groups"] as? [String] == [InnerFeedStore.appGroupID])
    }

    /// CloudKit's silent pushes wake the iPhone app in the background to bring changes in.
    @Test func theAppTakesRemoteNotifications() throws {
        #expect(try appPropertyList("Info.plist")["UIBackgroundModes"] as? [String] == ["remote-notification"])
    }
    #endif
}
