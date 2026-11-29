// ABOUTME: Tests for reading YouTube's json3 captions into captions of one word each.
// ABOUTME: Covers where each word starts and ends, what is left out, and which reader a file's extension picks.

import Foundation
import MutoCore
import Testing

private func range(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

@Suite("Word captions")
struct WordCaptionTests {
    @Test("each word is a caption that starts at its own time and ends where the next word starts")
    func words() {
        let file = parseWordCaptions(Data("""
        {"events":[
          {"tStartMs":0,"dDurationMs":900000,"id":1},
          {"tStartMs":1000,"dDurationMs":4000,"segs":[{"utf8":"Let's "},{"utf8":"say ","tOffsetMs":300},{"utf8":"you've","tOffsetMs":600}]},
          {"tStartMs":3000,"dDurationMs":2000,"aAppend":1,"segs":[{"utf8":"\\n"}]},
          {"tStartMs":3010,"dDurationMs":2000,"segs":[{"utf8":"somehow"}]}
        ]}
        """.utf8))
        #expect(file.captions == [
            Caption(text: "Let's", range: range(1, 1.3)),
            Caption(text: "say", range: range(1.3, 1.6)),
            Caption(text: "you've", range: range(1.6, 3.01)),
            Caption(text: "somehow", range: range(3.01, 5.01))
        ])
        #expect(file.skipped == 0)
    }

    @Test("the last word of a line stays until the line ends when the next line starts later than that")
    func pause() {
        let file = parseWordCaptions(Data("""
        {"events":[
          {"tStartMs":1000,"dDurationMs":1500,"segs":[{"utf8":"One "},{"utf8":"two.","tOffsetMs":500}]},
          {"tStartMs":9000,"dDurationMs":1000,"segs":[{"utf8":"Three"}]}
        ]}
        """.utf8))
        #expect(file.captions.map(\.range) == [range(1, 1.5), range(1.5, 2.5), range(9, 10)])
    }

    @Test("a line with no length ends at the next word, and is left out when there is none")
    func noLength() {
        let file = parseWordCaptions(Data("""
        {"events":[
          {"tStartMs":1000,"segs":[{"utf8":"One"}]},
          {"tStartMs":2000,"segs":[{"utf8":"Two"}]}
        ]}
        """.utf8))
        #expect(file.captions == [Caption(text: "One", range: range(1, 2))])
    }

    @Test("bytes that are not json3 captions give no captions")
    func notCaptions() {
        #expect(parseWordCaptions(Data("1\n00:00:01,000 --> 00:00:02,000\nOne\n".utf8)).captions.isEmpty)
        #expect(parseWordCaptions(Data("{}".utf8)).captions.isEmpty)
    }

    @Test("a file's extension picks its reader: json3 for word captions, and SRT otherwise")
    func byExtension() {
        let words = Data(#"{"events":[{"tStartMs":0,"dDurationMs":500,"segs":[{"utf8":"One"}]}]}"#.utf8)
        let entries = Data("1\n00:00:01,000 --> 00:00:02,000\nOne two\n".utf8)
        #expect(parseSubtitles(words, fileExtension: "JSON3").captions == [Caption(text: "One", range: range(0, 0.5))])
        #expect(parseSubtitles(entries, fileExtension: "srt").captions == [Caption(text: "One two", range: range(1, 2))])
    }
}
