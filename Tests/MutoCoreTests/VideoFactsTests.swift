// ABOUTME: Tests for picking a fetched video's track of word captions from the facts the fetching tool gives.
// ABOUTME: The facts are cut down to the parts that are read.

import Foundation
import MutoCore
import Testing

@Suite("Video facts")
struct VideoFactsTests {
    @Test("the track is the one in the language the video was recorded in", arguments: [
        (#"{"language": "es", "automatic_captions": {"es-orig": [{"ext": "json3"}], "es": [], "en": []}}"#, "es-orig"),
        (#"{"language": "en", "automatic_captions": {"ar-orig": [], "en-orig": [], "uk-orig": [], "en": []}}"#, "en-orig"),
        (#"{"language": "en-US", "automatic_captions": {"ar-orig": [], "en-orig": []}}"#, "en-orig"),
        (#"{"language": "pt-BR", "automatic_captions": {"pt-orig": [], "pt-BR-orig": []}}"#, "pt-BR-orig"),
        (#"{"language": null, "automatic_captions": {"fr-orig": []}}"#, "fr-orig"),
        (#"{"language": null, "automatic_captions": {"fr-orig": [], "en-orig": []}}"#, nil),
        (#"{"language": "en", "automatic_captions": {"en": []}}"#, nil),
        (#"{"title": "No captions"}"#, nil), ("not facts", nil)
    ])
    func track(facts: String, track: String?) {
        #expect(wordCaptionTrack(inFacts: Data(facts.utf8)) == track)
    }
}
