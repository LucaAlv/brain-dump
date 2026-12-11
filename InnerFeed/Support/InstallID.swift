import Foundation
import Security

/// This install of the app, so a delete request names the one install that may finish it early
/// (`Post.deletionRequestedBy`). A random id, never synced, kept in this device's Keychain: a backup restored
/// onto another device, or a migration to one, doesn't carry it, so two devices never share an id.
nonisolated enum InstallID {
    private static let key = "installID"

    static var current: String { id(keychain: DeviceKeychain(), defaults: .standard) }

    static func id(keychain: some InstallIDKeychain, defaults: UserDefaults) -> String {
        switch keychain.read() {
        case .found(let id):
            return id
        case .missing:
            let id = UUID().uuidString
            if keychain.add(id) { return id }
            return defaultsID(in: defaults)
        case .unavailable:
            return defaultsID(in: defaults)
        }
    }

    private static func defaultsID(in defaults: UserDefaults) -> String {
        if let id = defaults.string(forKey: key) { return id }
        let id = UUID().uuidString
        defaults.set(id, forKey: key)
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
