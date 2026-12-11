import Foundation
import Testing

/// Which id this install names in its delete requests (`InstallID`): one kept in this device's Keychain,
/// which no backup or migration carries to another device, or in a fallback file backups skip where the
/// Keychain refuses. The id never changes, so every request this install stamped stays its own.
@Suite("Install id")
final class InstallIDTests {
    /// A Keychain that holds at most one id, and can refuse reads and writes as an unsigned build's does.
    final class FakeKeychain: InstallIDKeychain {
        var stored: String?
        var refuses = false
        var refusesWrites = false
        /// An id another process of this install adds just before this one tries, as the share extension may.
        var addedElsewhere: String?

        func read() -> InstallIDKeychainRead {
            if refuses { return .unavailable }
            return stored.map { .found($0) } ?? .missing
        }

        func add(_ id: String) -> Bool {
            guard !refuses, !refusesWrites else { return false }
            if let other = addedElsewhere { stored = other; return false }
            stored = id
            return true
        }
    }

    final class FakeFallback: InstallIDFallback {
        var stored: String?
        func read() -> String? { stored }
        func write(_ id: String) { stored = id }
    }

    let keychain = FakeKeychain()
    let fallback = FakeFallback()

    func id() -> String { InstallID.id(keychain: keychain, fallback: fallback) }

    @Test func anIdInTheKeychainIsUsedAsItIs() {
        keychain.stored = "Keychain id"
        #expect(id() == "Keychain id")
    }

    @Test func aNewInstallMakesAnIdAndKeepsItInTheKeychain() {
        let made = id()
        #expect(keychain.stored == made)
        #expect(id() == made)
    }

    @Test(arguments: [true, false])
    func whereTheKeychainRefusesTheIdIsKeptInTheFallback(readsToo: Bool) {
        keychain.refuses = readsToo
        keychain.refusesWrites = true
        let kept = id()
        #expect(fallback.stored == kept)
        #expect(id() == kept)
    }

    /// The Keychain refused at one launch, so this install stamped its deletes with the fallback id, and
    /// works at the next: it takes that id, so those deletes are still this install's to finish.
    @Test func aKeychainThatRefusedOnceTakesTheIdUsedMeanwhile() {
        keychain.refuses = true
        let meanwhile = id()
        keychain.refuses = false
        #expect(id() == meanwhile)
        #expect(keychain.stored == meanwhile)
    }

    /// Another process of this install added its id first, so this one's add finds the item taken.
    @Test func anAddThatFindsAnIdAddedMeanwhileUsesIt() {
        keychain.addedElsewhere = "Added by the extension"
        #expect(id() == "Added by the extension")
        #expect(fallback.stored == nil)
    }

    /// A backup restored onto another device must not bring this device's fallback id.
    @Test func theFallbackFileKeepsTheIdAndBackupsSkipIt() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "InstallIDTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = InstallIDFile(url: folder.appending(path: "InstallID"))
        #expect(file.read() == nil)

        file.write("Fallback id")
        #expect(file.read() == "Fallback id")
        #expect(try file.url.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
    }
}
