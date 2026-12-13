import Foundation

/// Which post stays selected in the Mac timeline when its list changes.
enum TimelineSelection {
    /// The post to select after the list went from `previous` to `current`, both newest first.
    static func keep(_ selected: UUID?, previous: [UUID], current: [UUID]) -> UUID? {
        guard let selected else { return nil }
        let remaining = Set(current)
        if remaining.contains(selected) { return selected }
        guard let index = previous.firstIndex(of: selected) else { return nil }
        return previous[(index + 1)...].first(where: remaining.contains)
            ?? previous[..<index].last(where: remaining.contains)
    }
}
