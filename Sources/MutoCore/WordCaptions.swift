// ABOUTME: Reads YouTube's json3 captions into captions of one word each, and picks a subtitle file's reader by its extension.
// ABOUTME: Pure data handling: the file itself is read by whoever calls this.

import Foundation

/// The parts of a json3 file that are read. A file is a list of events; an event with words is a line of them, each with
/// its time after the line's start. Events that only break the line or set up the window have no words.
private struct WordCaptionFile: Decodable {
    struct Event: Decodable {
        var tStartMs: Int?
        var dDurationMs: Int?
        var segs: [Word]?
    }

    struct Word: Decodable {
        var utf8: String?
        var tOffsetMs: Int?
    }

    var events: [Event]
}

/// A word with its start and the end of its line, in milliseconds. A line with no length has no end.
private struct TimedWord {
    var text: String
    var start: Int
    var lineEnd: Int?
}

/// Reads the bytes of a json3 file. Each word becomes a caption that starts at the word's time and ends where the next word
/// starts, or where its own line ends when that is sooner, as after the last word before a pause.
/// Bytes that are no json3 file give no captions.
public func parseWordCaptions(_ data: Data) -> SubtitleFile {
    guard let file = try? JSONDecoder().decode(WordCaptionFile.self, from: data) else { return SubtitleFile(captions: [], skipped: 0) }
    var words: [TimedWord] = []
    for event in file.events {
        guard let lineStart = event.tStartMs else { continue }
        for word in event.segs ?? [] {
            let text = (word.utf8 ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            words.append(TimedWord(text: text, start: lineStart + (word.tOffsetMs ?? 0), lineEnd: event.dDurationMs.map { lineStart + $0 }))
        }
    }
    words.sort { $0.start < $1.start }
    var captions: [Caption] = []
    for (index, word) in words.enumerated() {
        let next = index + 1 < words.count ? words[index + 1].start : nil
        guard let end = [next, word.lineEnd].compactMap({ $0 }).min(), end > word.start else { continue }
        captions.append(Caption(text: word.text, range: TimeRange(start: Time(seconds: Double(word.start) / 1000), end: Time(seconds: Double(end) / 1000))))
    }
    return SubtitleFile(captions: captions, skipped: 0)
}

/// Reads a subtitle file by the kind its extension names: json3 as captions of one word each, and anything else as SRT.
public func parseSubtitles(_ data: Data, fileExtension: String) -> SubtitleFile {
    fileExtension.lowercased() == "json3" ? parseWordCaptions(data) : parseSRT(data)
}
