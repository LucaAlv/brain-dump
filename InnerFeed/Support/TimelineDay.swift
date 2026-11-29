import Foundation

/// One day of the timeline: its posts, newest first.
struct TimelineDay: Identifiable {
    /// The start of the day in the calendar's time zone.
    let day: Date
    let posts: [Post]

    var id: Date { day }

    /// Groups posts by calendar day, newest day first, whatever order they come in.
    static func group(_ posts: [Post], calendar: Calendar = .current) -> [TimelineDay] {
        Dictionary(grouping: posts) { calendar.startOfDay(for: $0.createdAt) }
            .map { TimelineDay(day: $0.key, posts: $0.value.sorted { $0.createdAt > $1.createdAt }) }
            .sorted { $0.day > $1.day }
    }
}
