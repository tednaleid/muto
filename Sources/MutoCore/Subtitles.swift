// ABOUTME: Reads an SRT subtitle file into captions, one for each entry, with formatting tags removed.
// ABOUTME: Pure text handling: the file itself is read by whoever calls this.

import Foundation

/// What was read from a subtitle file.
public struct SubtitleFile: Equatable, Sendable {
    /// One caption for each entry that could be read, in order of their starts. None has a place, size or colour of its own.
    public var captions: [Caption]
    /// How many entries could not be read.
    public var skipped: Int
}

/// Reads the bytes of an SRT file: as UTF-8, with or without a byte order mark, or failing that as Windows Latin.
public func parseSRT(_ data: Data) -> SubtitleFile {
    parseSRT(String(bytes: data, encoding: .utf8) ?? String(bytes: data, encoding: .windowsCP1252) ?? String(bytes: data, encoding: .isoLatin1) ?? "")
}

/// Reads the text of an SRT file. Entries are separated by blank lines; each has an optional number, a line of times written
/// `start --> end`, and its text. An entry that runs into the next one ends where the next begins, since both are drawn in one place.
public func parseSRT(_ text: String) -> SubtitleFile {
    let lines = text.replacingOccurrences(of: "\u{FEFF}", with: "").replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
    var captions: [Caption] = []
    var skipped = 0
    for entry in lines.split(whereSeparator: { $0.allSatisfy(\.isWhitespace) }) {
        guard let timing = entry.firstIndex(where: { $0.contains("-->") }), let range = subtitleRange(entry[timing]) else {
            skipped += 1
            continue
        }
        let text = entry[(timing + 1)...].map(withoutTags).filter { !$0.isEmpty }.joined(separator: "\n")
        if !text.isEmpty {
            captions.append(Caption(text: text, range: range))
        }
    }
    captions.sort { $0.range.start < $1.range.start }
    for index in captions.indices.dropLast() where captions[index + 1].range.start < captions[index].range.end {
        captions[index].range.end = captions[index + 1].range.start
    }
    return SubtitleFile(captions: captions.filter { !$0.range.isEmpty }, skipped: skipped)
}

/// The times on a line written `start --> end`, where the end is after the start. Anything after the end's time is ignored.
private func subtitleRange(_ line: String) -> TimeRange? {
    let sides = line.components(separatedBy: "-->")
    guard sides.count == 2, let start = subtitleTime(sides[0]), let end = sides[1].split(separator: " ").first.flatMap({ subtitleTime(String($0)) }),
          end > start
    else { return nil }
    return TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

/// Seconds from `hours:minutes:seconds`, with the hours optional and a comma or a full stop before the fraction of a second.
private func subtitleTime(_ text: String) -> Double? {
    let parts = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".").split(separator: ":", omittingEmptySubsequences: false)
    guard (2...3).contains(parts.count), let seconds = Double(parts[parts.count - 1]), seconds >= 0, seconds.isFinite else { return nil }
    var total = seconds
    for (place, part) in parts.dropLast().reversed().enumerated() {
        guard let whole = Int(part), whole >= 0 else { return nil }
        total += Double(whole) * (place == 0 ? 60 : 3600)
    }
    return total
}

/// A line without its formatting tags, such as `<i>` and `{\an8}`, and without the space around it.
private func withoutTags(_ line: String) -> String {
    line.replacing(#/</?[A-Za-z][^>]*>|\{\\[^}]*\}/#, with: "").trimmingCharacters(in: .whitespaces)
}
