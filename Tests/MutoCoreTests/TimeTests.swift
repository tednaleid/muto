// ABOUTME: Tests for Time and TimeRange.
// ABOUTME: Covers ordering, duration, emptiness and the half-open containment rule.

import MutoCore
import Testing

@Suite("Time")
struct TimeTests {
    @Test("times order by their seconds")
    func ordering() {
        #expect(Time(seconds: 1.5) < Time(seconds: 2))
        #expect(Time.zero == Time(seconds: 0))
    }

    @Test("a range's duration is its end minus its start")
    func duration() {
        let range = TimeRange(start: Time(seconds: 2), end: Time(seconds: 6.5))
        #expect(range.duration == Time(seconds: 4.5))
    }

    @Test("a range whose end is not after its start is empty")
    func emptiness() {
        #expect(TimeRange(start: Time(seconds: 3), end: Time(seconds: 3)).isEmpty)
        #expect(TimeRange(start: Time(seconds: 3), end: Time(seconds: 2)).isEmpty)
        #expect(!TimeRange(start: Time(seconds: 3), end: Time(seconds: 3.1)).isEmpty)
    }

    @Test("a range contains its start and excludes its end")
    func containment() {
        let range = TimeRange(start: Time(seconds: 2), end: Time(seconds: 4))
        #expect(range.contains(Time(seconds: 2)))
        #expect(range.contains(Time(seconds: 3.99)))
        #expect(!range.contains(Time(seconds: 4)))
        #expect(!range.contains(Time(seconds: 1.99)))
    }
}
