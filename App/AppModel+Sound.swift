// ABOUTME: The source's sound in the preview: whether it is on, how loud, and keeping it in step with the frames played.
// ABOUTME: Core decides when sound starts or stops; this passes that on to the player and keeps the settings.

import Foundation
import MutoCore

/// Whether sound is on and how loud, as kept between launches.
enum SoundSettings {
    private static let isOnKey = "soundIsOn"
    private static let volumeKey = "soundVolume"

    static var isOn: Bool {
        get { UserDefaults.standard.object(forKey: isOnKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: isOnKey) }
    }

    static var volume: Double {
        get { UserDefaults.standard.object(forKey: volumeKey) as? Double ?? 1 }
        set { UserDefaults.standard.set(newValue, forKey: volumeKey) }
    }
}

extension AppModel {
    /// A GIF has no sound, and neither has a video without a sound track.
    var hasSound: Bool { source?.sound != nil }

    /// The source time of the sound being heard, when there is any.
    var heardSound: Time? {
        if case .at(let time) = source?.sound?.heard { return time }
        return nil
    }

    /// Called as each frame of playback is shown, with the source time of the frame before it.
    func cueSound(after previous: Time?, at current: Time) {
        guard let source, let sound = source.sound else { return }
        // Sound is heard only at the output's own speed, played forward.
        guard soundIsOn, soundVolume > 0, playbackRate == 1 else {
            sound.stop()
            return
        }
        let info = source.renderer.info
        let cue = soundCue(
            previous: previous, current: current, heard: sound.heard, speed: source.editor.project.speed,
            sourceFrame: 1 / (info.nominalFrameRate > 0 ? info.nominalFrameRate : 25)
        )
        switch cue {
        case .silent: sound.stop()
        case .start(let time): sound.play(from: time, rate: source.editor.project.speed)
        case .carryOn: break
        }
    }

    func soundSettingsChanged() {
        SoundSettings.isOn = soundIsOn
        SoundSettings.volume = soundVolume
        source?.sound?.volume = soundVolume
        if !soundIsOn { source?.sound?.stop() }
    }
}
