import Foundation
import os

/// Failures the person doesn't see, for `log show --predicate 'subsystem == "de.lucaveh.InnerFeed"'`.
/// Only the operation, a reason code, a count and the error's domain and code are logged: never file names,
/// paths, photo data, post text or `localizedDescription`, which can hold a path.
nonisolated enum AppLog {
    static let save = Logger(subsystem: "de.lucaveh.InnerFeed", category: "save")
    static let photos = Logger(subsystem: "de.lucaveh.InnerFeed", category: "photos")

    static func failure(_ logger: Logger, _ operation: String, reason: String, count: Int = 1, error: (any Error)? = nil) {
        let domain = (error as NSError?)?.domain ?? "-"
        let code = (error as NSError?)?.code ?? 0
        logger.error("\(operation, privacy: .public) \(reason, privacy: .public) count=\(count, privacy: .public) error=\(domain, privacy: .public)/\(code, privacy: .public)")
    }
}
