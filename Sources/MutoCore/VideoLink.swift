// ABOUTME: Reads a YouTube video's id out of a link or a bare id, and names the files a fetched video is kept in.
// ABOUTME: Also reads how far a fetch has got from a line of the fetching tool's output.

import Foundation

/// The id of the YouTube video that `text` names: a link to it in any of the forms YouTube gives, or the id alone. Nil for anything else.
public func youTubeVideoID(in text: String) -> String? {
    let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    if isYouTubeVideoID(text) { return text }
    guard !text.contains(" "), let link = URLComponents(string: text.contains("://") ? text : "https://" + text),
          let host = link.host?.lowercased() else { return nil }
    let parts = link.path.split(separator: "/").map(String.init)
    var candidate: String?
    if host == "youtu.be" {
        candidate = parts.first
    } else if host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "www.youtube-nocookie.com" {
        if parts == ["watch"] {
            candidate = link.queryItems?.first { $0.name == "v" }?.value
        } else if parts.count == 2, ["shorts", "embed", "live", "v"].contains(parts[0]) {
            candidate = parts[1]
        }
    }
    return candidate.flatMap { isYouTubeVideoID($0) ? $0 : nil }
}

/// The link to the YouTube video with this id.
public func youTubeLink(toVideo id: String) -> URL? {
    URL(string: "https://www.youtube.com/watch?v=\(id)")
}

private func isYouTubeVideoID(_ text: String) -> Bool {
    text.count == 11 && text.unicodeScalars.allSatisfy { $0.isASCII && (CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_") }
}

/// The longest a fetched video's title is kept in its file's name.
private let longestTitleInName = 80

/// The name, without an extension, of the files a fetched video is kept in: its title, then its id in brackets, which finds it again.
public func fetchedVideoName(title: String, id: String) -> String {
    let unsafe = CharacterSet(charactersIn: "/:\\").union(.newlines).union(.controlCharacters)
    let cleaned = String(title.unicodeScalars.map { unsafe.contains($0) ? "-" : Character($0) })
        .trimmingCharacters(in: .whitespaces)
    let kept = String(cleaned.prefix(longestTitleInName)).trimmingCharacters(in: .whitespaces)
    return kept.isEmpty ? "[\(id)]" : "\(kept) [\(id)]"
}

/// The word a progress line begins with. The fetching tool is told to print its progress as this word, the bytes it has,
/// the total it knows and the total it estimates, with NA for a number it has not got.
public let fetchProgressWord = "muto-progress"

/// How much of a file has been fetched, from 0 to 1, as a progress line says. Nil for any other line, and while no total is known.
public func fetchFraction(fromProgressLine line: String) -> Double? {
    let words = line.split(separator: " ")
    guard words.count == 4, words[0] == fetchProgressWord, let got = Double(words[1]),
          let total = Double(words[2]) ?? Double(words[3]), total > 0 else { return nil }
    return min(max(got / total, 0), 1)
}
