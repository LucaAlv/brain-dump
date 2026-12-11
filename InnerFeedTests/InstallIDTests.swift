import Foundation
import Testing

/// Which id this install names in its delete requests (`InstallID`): one kept in this device's Keychain,
/// which no backup or migration carries to another device, or in defaults where the Keychain refuses.
@Suite("Install id")
final class InstallIDTests {
    /// A Keychain that holds at most one id, and can refuse reads and writes as an unsigned build's does.
    final class FakeKeychain: InstallIDKeychain {
        var stored: String?
        var refuses = false
        var refusesWrites = false

        func read() -> InstallIDKeychainRead {
            if refuses { return .unavailable }
            return stored.map { .found($0) } ?? .missing
        }

        func add(_ id: String) -> Bool {
            guard !refuses, !refusesWrites else { return false }
            stored = id
            return true
        }
    }

    let suite = "InstallIDTests-\(UUID().uuidString)"
    let defaults: UserDefaults
    let keychain = FakeKeychain()

    init() throws { defaults = try #require(UserDefaults(suiteName: suite)) }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    func id() -> String { InstallID.id(keychain: keychain, defaults: defaults) }

    @Test func anIdInTheKeychainIsUsedAsItIs() {
        keychain.stored = "Keychain id"
        #expect(id() == "Keychain id")
    }

    /// A backup restored onto a second device brings the first device's defaults, so an id found there is
    /// never moved into the Keychain.
    @Test func aDeviceWithoutAKeychainIdMakesItsOwn() {
        defaults.set("Restored from a backup", forKey: "installID")
        let made = id()
        #expect(made != "Restored from a backup")
        #expect(keychain.stored == made)
        #expect(id() == made)
    }

    @Test(arguments: [true, false])
    func whereTheKeychainRefusesTheIdIsKeptInDefaults(readsToo: Bool) {
        keychain.refuses = readsToo
        keychain.refusesWrites = true
        let kept = id()
        #expect(defaults.string(forKey: "installID") == kept)
        #expect(id() == kept)
    }
}
