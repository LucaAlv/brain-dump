import Foundation
import Security

/// This install of the app, so a delete request names the one install that may finish it early
/// (`Post.deletionRequestedBy`). A random id, never synced, kept in this device's Keychain: a backup restored
/// onto another device, or a migration to one, doesn't carry it, so two devices never share an id. Where
/// the Keychain refuses, the id is kept in a file backups skip, and moved into the Keychain once it works,
/// so the id never changes and every delete this install stamped stays its own to finish.
nonisolated enum InstallID {
    /// Read once per launch, so every request this run stamps names the same install.
    static let current: String = id(keychain: DeviceKeychain(), fallback: InstallIDFile.inApplicationSupport)

    static func id(keychain: some InstallIDKeychain, fallback: some InstallIDFallback) -> String {
        switch keychain.read() {
        case .found(let id):
            return id
        case .missing:
            let id = fallback.read() ?? UUID().uuidString
            if keychain.add(id) { return id }
            // Another process of this install, such as an extension, may have added its id just before.
            if case .found(let added) = keychain.read() { return added }
            return fallbackID(id, in: fallback)
        case .unavailable:
            return fallbackID(fallback.read() ?? UUID().uuidString, in: fallback)
        }
    }

    /// The fallback's id, or `id` once the fallback keeps it.
    private static func fallbackID(_ id: String, in fallback: some InstallIDFallback) -> String {
        if let kept = fallback.read() { return kept }
        fallback.write(id)
        return id
    }
}

nonisolated enum InstallIDKeychainRead: Equatable {
    case found(String)
    case missing
    /// The Keychain refused, as it does in an unsigned build on the Mac.
    case unavailable
}

/// Where `InstallID` keeps the id.
nonisolated protocol InstallIDKeychain {
    func read() -> InstallIDKeychainRead
    /// Stores the id, returning whether the Keychain took it.
    func add(_ id: String) -> Bool
}

/// The install id's item in this device's Keychain: never synced through iCloud Keychain, and readable
/// only on this device once it has been unlocked after a restart.
nonisolated struct DeviceKeychain: InstallIDKeychain {
    private var item: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "de.lucaveh.InnerFeed.installID",
            kSecAttrAccount as String: "installID",
            kSecUseDataProtectionKeychain as String: true,
        ]
    }

    func read() -> InstallIDKeychainRead {
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        switch SecItemCopyMatching(query as CFDictionary, &result) {
        case errSecSuccess:
            guard let data = result as? Data, let id = String(data: data, encoding: .utf8) else { return .unavailable }
            return .found(id)
        case errSecItemNotFound:
            return .missing
        default:
            return .unavailable
        }
    }

    func add(_ id: String) -> Bool {
        var attributes = item
        attributes[kSecValueData as String] = Data(id.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }
}

/// Where `InstallID` keeps the id while the Keychain refuses.
nonisolated protocol InstallIDFallback {
    func read() -> String?
    func write(_ id: String)
}

/// The install id in a file of the app's own, which backups skip, so a backup restored onto another
/// device doesn't bring it.
nonisolated struct InstallIDFile: InstallIDFallback {
    let url: URL

    static var inApplicationSupport: InstallIDFile {
        InstallIDFile(url: URL.applicationSupportDirectory.appending(path: "InstallID"))
    }

    func read() -> String? {
        (try? String(contentsOf: url, encoding: .utf8)).flatMap { $0.isEmpty ? nil : $0 }
    }

    func write(_ id: String) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Data(id.utf8).write(to: url, options: .atomic)
        var skipped = URLResourceValues()
        skipped.isExcludedFromBackup = true
        var marked = url
        try? marked.setResourceValues(skipped)
    }
}
