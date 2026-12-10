import Foundation

/// This install of the app, so a delete request names the one install that may finish it early
/// (`Post.deletionRequestedBy`). A random id kept in the app's own defaults and never synced: each device
/// has its own, and a reinstall starts a new one.
nonisolated enum InstallID {
    private static let key = "installID"

    static var current: String {
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }
}
