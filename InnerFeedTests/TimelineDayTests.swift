import Foundation
import Testing

@Suite("Timeline days")
struct TimelineDayTests {
    let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()

    func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    @Test func groupsByCalendarDayNewestFirstAndSplitsAtMidnight() {
        let posts = [
            Post(text: "morning", now: at(28, 9, 0)),
            Post(text: "next day", now: at(29, 8, 0)),
            Post(text: "late", now: at(28, 23, 59)),
            Post(text: "just after midnight", now: at(29, 0, 1)),
        ]
        let days = TimelineDay.group(posts, calendar: calendar)
        #expect(days.map(\.day) == [at(29, 0, 0), at(28, 0, 0)])
        #expect(days.map { $0.posts.map(\.text) } == [["next day", "just after midnight"], ["late", "morning"]])
    }
}
