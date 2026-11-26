// ABOUTME: Tests for reading an SRT subtitle file into captions.
// ABOUTME: Covers times, text over several lines, tags, entries that cannot be read, and entries that overlap.

import Foundation
import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

@Suite("Subtitles")
struct SubtitleTests {
    @Test("each entry becomes a caption with the entry's times and text")
    func entries() {
        let file = parseSRT("""
        1
        00:00:01,368 --> 00:00:03,136
        Hello

        2
        01:02:03,500 --> 01:02:04,000
        Goodbye
        """)
        #expect(file.captions == [Caption(text: "Hello", range: range(1.368, 3.136)), Caption(text: "Goodbye", range: range(3723.5, 3724))])
        #expect(file.skipped == 0)
    }

    @Test("an entry's lines of text are kept as lines")
    func lines() {
        let file = parseSRT("1\n00:00:01,000 --> 00:00:02,000\nOne\nTwo\n")
        #expect(file.captions.map(\.text) == ["One\nTwo"])
    }

    @Test("Windows line endings, a byte order mark, a full stop before the milliseconds and a missing number are all read")
    func variants() {
        let text = "\u{FEFF}1\r\n00:00:01.500 --> 00:00:02.250\r\nOne\r\n\r\n00:03,000 --> 00:04,000\r\nTwo\r\n"
        let file = parseSRT(Data(text.utf8))
        #expect(file.captions == [Caption(text: "One", range: range(1.5, 2.25)), Caption(text: "Two", range: range(3, 4))])
        #expect(file.skipped == 0)
    }

    @Test("text that is not UTF-8 is read as Windows Latin")
    func latin() {
        let data = Data("1\n00:00:01,000 --> 00:00:02,000\ncaf".utf8) + Data([0xE9])
        #expect(parseSRT(data).captions.map(\.text) == ["caf\u{E9}"])
    }

    @Test("formatting tags are removed, and other angle brackets are kept")
    func tags() {
        let file = parseSRT("""
        1
        00:00:01,000 --> 00:00:02,000 X1:10 X2:20
        {\\an8}<i>Hello</i> <font color="#ff0000">there</font>

        2
        00:00:03,000 --> 00:00:04,000
        >> HELLO, 1 < 2
        """)
        #expect(file.captions.map(\.text) == ["Hello there", ">> HELLO, 1 < 2"])
    }

    @Test("an entry that cannot be read is counted and the rest are kept")
    func skipped() {
        let file = parseSRT("""
        1
        00:00:01,000 --> 00:00:02,000
        One

        2
        not a time
        Two

        3
        00:00:05,000 --> 00:00:04,000
        Three

        4
        00:00:06,000 --> 00:00:07,000
        Four
        """)
        #expect(file.captions.map(\.text) == ["One", "Four"])
        #expect(file.skipped == 2)
    }

    @Test("an entry with no text is left out and is not counted as unreadable")
    func empty() {
        let file = parseSRT("1\n00:00:01,000 --> 00:00:02,000\n<i></i>\n\n2\n00:00:03,000 --> 00:00:04,000\nTwo\n")
        #expect(file.captions.map(\.text) == ["Two"])
        #expect(file.skipped == 0)
    }

    @Test("an entry that runs into the next one ends where the next begins")
    func overlap() {
        let file = parseSRT("""
        1
        00:00:09,909 --> 00:00:11,511
        One

        2
        00:00:11,510 --> 00:00:15,280
        Two
        """)
        #expect(file.captions.map(\.range) == [range(9.909, 11.51), range(11.51, 15.28)])
    }

    @Test("text with no entries in it gives no captions")
    func nothing() {
        #expect(parseSRT("").captions.isEmpty)
        #expect(parseSRT("just some words").skipped == 1)
    }
}
