// ABOUTME: Reads a YouTube video's id out of a link or a bare id, and names the files a fetched video is kept in.
// ABOUTME: Also reads the video's title, and how far a fetch has got, from the lines the fetching tool prints.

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

/// The largest size a video is fetched at, as the length of the picture's shorter side, so that it means the same for an upright video.
public enum FetchSize: Int, CaseIterable, Sendable {
    case p720 = 720
    case p1080 = 1080
    case p1440 = 1440
    case p2160 = 2160

    public var name: String { self == .p2160 ? "4K" : "\(rawValue)p" }
}

/// What a fetched video's file name ends with: its id, and the size it was fetched up to when that is not the usual one.
/// The same video fetched up to another size is another file, since a project can depend on the one it was made with.
private func fetchedVideoMark(id: String, upTo size: FetchSize) -> String {
    size == .p720 ? "[\(id)]" : "[\(id) up to \(size.name)]"
}

/// The longest a fetched video's title is kept in its file's name.
private let longestTitleInName = 80

/// The name, without an extension, of the files a fetched video is kept in: its title, then its id in brackets, which finds it again.
public func fetchedVideoName(title: String, id: String, upTo size: FetchSize) -> String {
    let unsafe = CharacterSet(charactersIn: "/:\\").union(.newlines).union(.controlCharacters)
    let cleaned = String(title.unicodeScalars.map { unsafe.contains($0) ? "-" : Character($0) })
        .trimmingCharacters(in: .whitespaces)
    let kept = String(cleaned.prefix(longestTitleInName)).trimmingCharacters(in: .whitespaces)
    let mark = fetchedVideoMark(id: id, upTo: size)
    return kept.isEmpty ? mark : "\(kept) \(mark)"
}

/// Whether a file is the video with this id, fetched up to this size, as its name says.
public func isFetchedVideo(_ file: URL, id: String, upTo size: FetchSize) -> Bool {
    file.lastPathComponent.hasSuffix(fetchedVideoMark(id: id, upTo: size) + ".mp4")
}

/// The id of the video that a file was fetched from, up to any size, as its name says. Nil for a file with any other name.
public func fetchedVideoID(of file: URL) -> String? {
    guard let mark = file.lastPathComponent.firstMatch(of: #/\[([A-Za-z0-9_-]{11})(?: up to [0-9A-Za-z]+)?\]\.mp4$/#) else { return nil }
    let id = String(mark.1)
    return FetchSize.allCases.contains { isFetchedVideo(file, id: id, upTo: $0) } ? id : nil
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

/// The word the title line begins with. The fetching tool is told to print the video's title after it, before it fetches the video.
public let fetchTitleWord = "muto-title"

/// The video's title, as the title line says. Nil for any other line, and for a title with nothing in it.
public func fetchedTitle(fromLine line: String) -> String? {
    guard line.hasPrefix(fetchTitleWord + " ") else { return nil }
    let title = line.dropFirst(fetchTitleWord.count + 1).trimmingCharacters(in: .whitespaces)
    return title.isEmpty ? nil : title
}
