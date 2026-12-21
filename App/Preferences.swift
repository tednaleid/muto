// ABOUTME: What the user has chosen in the Settings window, kept between launches: how a new edit starts and what the app offers.
// ABOUTME: The Settings window writes these by their keys; the model reads them when a source is opened.

import Foundation
import MutoCore

enum Preferences {
    enum Key {
        static let previewEnlarges = "previewEnlarges"
        static let offersSubtitles = "offersSubtitles"
        static let frameRate = "newEditFrameRate"
        static let quality = "newEditQuality"
        static let loop = "newEditLoop"
        static let captionSize = "newEditCaptionSize"
        static let captionColor = "newEditCaptionColor"
        static let captionHeight = "newEditCaptionHeight"
        static let fetchSize = "fetchSize"
    }

    /// What each is until the user chooses otherwise. A frame rate of zero stands for the source's default rate.
    enum Initial {
        static let previewEnlarges = true
        static let offersSubtitles = true
        static let frameRate = 0.0
        static let quality = Project().quality
        static let loop = Project().loop.rawValue
        static let captionSize = CaptionStyle().size
        static let captionColor = CaptionStyle().color
        static let captionHeight = CaptionStyle().y
        static let fetchSize = FetchSize.p720
    }

    private static var store: UserDefaults { .standard }

    static var previewEnlarges: Bool {
        get { store.object(forKey: Key.previewEnlarges) as? Bool ?? Initial.previewEnlarges }
        set { store.set(newValue, forKey: Key.previewEnlarges) }
    }

    /// Whether subtitles found beside a source just opened are offered for import.
    static var offersSubtitles: Bool { store.object(forKey: Key.offersSubtitles) as? Bool ?? Initial.offersSubtitles }

    /// The largest size a YouTube video is fetched at.
    static var fetchSize: FetchSize { (store.object(forKey: Key.fetchSize) as? Int).flatMap(FetchSize.init) ?? Initial.fetchSize }

    /// The edit a source starts with when it is opened without a project file.
    static var newProject: Project {
        let rate = store.object(forKey: Key.frameRate) as? Double ?? Initial.frameRate
        var style = CaptionStyle()
        style.size = store.object(forKey: Key.captionSize) as? Double ?? Initial.captionSize
        style.color = store.string(forKey: Key.captionColor) ?? Initial.captionColor
        style.y = store.object(forKey: Key.captionHeight) as? Double ?? Initial.captionHeight
        return Project(
            captionStyle: style, fps: rate > 0 ? .fixed(rate) : nil,
            loop: LoopMode(rawValue: store.string(forKey: Key.loop) ?? Initial.loop) ?? .forever,
            quality: store.object(forKey: Key.quality) as? Int ?? Initial.quality
        )
    }
}
