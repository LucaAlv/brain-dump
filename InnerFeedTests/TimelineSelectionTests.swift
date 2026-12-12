import Foundation
import Testing

/// Which post the Mac timeline keeps selected when posts come and go (`TimelineSelection`).
@Suite("Timeline selection")
struct TimelineSelectionTests {
    /// Newest first, as the timeline shows them.
    let a = UUID(), b = UUID(), c = UUID(), d = UUID(), e = UUID()

    @Test func aSelectionStillInTheListStays() {
        #expect(TimelineSelection.keep(c, previous: [a, b, c, d], current: [e, a, b, c, d]) == c)
    }

    /// Deleted here, deleted or hidden from another device: the next older post takes its place.
    @Test func whenTheSelectedPostGoesTheNextOlderOneIsSelected() {
        #expect(TimelineSelection.keep(b, previous: [a, b, c, d], current: [a, c, d]) == c)
    }

    @Test func whenTheOldestPostGoesTheNearestNewerOneIsSelected() {
        #expect(TimelineSelection.keep(d, previous: [a, b, c, d], current: [a, b, c]) == c)
    }

    @Test func whenSeveralGoAtOnceTheNearestSurvivorIsSelected() {
        #expect(TimelineSelection.keep(c, previous: [a, b, c, d, e], current: [a, e]) == e)
        #expect(TimelineSelection.keep(d, previous: [a, b, c, d, e], current: [a, b]) == b)
    }

    @Test func anEmptyListOrNoSelectionSelectsNothing() {
        #expect(TimelineSelection.keep(b, previous: [a, b], current: []) == nil)
        #expect(TimelineSelection.keep(nil, previous: [a, b], current: [a, b]) == nil)
    }

    /// An undone delete selects the post before the list shows it again.
    @Test func aSelectionNotInTheOldListButInTheNewOneStays() {
        #expect(TimelineSelection.keep(c, previous: [a, b], current: [a, b, c]) == c)
    }

    @Test func aSelectionInNeitherListSelectsNothing() {
        #expect(TimelineSelection.keep(e, previous: [a, b], current: [a, b, c]) == nil)
    }
}
