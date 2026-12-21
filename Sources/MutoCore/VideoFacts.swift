// ABOUTME: What the fetching tool's file of facts about a video says of its captions.
// ABOUTME: Picks the track to fetch: YouTube's own captions of what is said in the video as it was recorded.

import Foundation

/// The track of word captions to fetch, given the facts the fetching tool wrote about the video. Nil when there is none.
/// A video dubbed into other languages has a track for each, so the one in the video's own language is taken.
public func wordCaptionTrack(inFacts json: Data) -> String? {
    struct Facts: Decodable {
        struct Track: Decodable {}
        var language: String?
        var automaticCaptions: [String: [Track]]?
    }
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    guard let facts = try? decoder.decode(Facts.self, from: json) else { return nil }
    let suffix = "-orig"
    let tracks = (facts.automaticCaptions ?? [:]).keys.filter { $0.hasSuffix(suffix) }
    // A language can come with a region, as in en-US, which its track may not have.
    let spoken = facts.language.map { [$0, String($0.prefix { $0 != "-" })] } ?? []
    if let own = spoken.map({ $0 + suffix }).first(where: tracks.contains) { return own }
    return tracks.count == 1 ? tracks.first : nil
}
