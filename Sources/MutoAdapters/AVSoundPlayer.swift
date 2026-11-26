// ABOUTME: Plays a video's sound for the preview with AVPlayer, from any source time and at any speed with the pitch kept.
// ABOUTME: Only the sound is played: the player is given the audio track alone.

import AVFoundation
import MutoCore

/// The sound of the file at `url`, or nil when it has none, as a GIF never does.
@MainActor
public func openSound(at url: URL) async -> (any SoundPlayer)? {
    let asset = AVURLAsset(url: url)
    guard let track = try? await asset.loadTracks(withMediaType: .audio).first,
          let range = try? await track.load(.timeRange)
    else { return nil }
    let composition = AVMutableComposition()
    guard let sound = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid),
          (try? sound.insertTimeRange(range, of: track, at: range.start)) != nil
    else { return nil }
    return AVSoundPlayer(item: AVPlayerItem(asset: composition))
}

@MainActor
final class AVSoundPlayer: SoundPlayer {
    private let player: AVPlayer
    private var isPlaying = false
    /// Until this moment after a start, the player's time is not to be trusted.
    private var settled = ContinuousClock.now

    /// How long the player is given to reach the time it was started at.
    private static let settling = Duration.seconds(0.4)

    init(item: AVPlayerItem) {
        item.audioTimePitchAlgorithm = .timeDomain
        player = AVPlayer(playerItem: item)
        // Starting at a set time needs the player not to wait for a buffer of its own choosing.
        player.automaticallyWaitsToMinimizeStalling = false
    }

    var volume: Double {
        get { Double(player.volume) }
        set { player.volume = Float(newValue) }
    }

    var heard: HeardSound {
        guard isPlaying else { return .silent }
        let seconds = player.currentTime().seconds
        return ContinuousClock.now < settled || !seconds.isFinite ? .starting : .at(Time(seconds: seconds))
    }

    func play(from time: Time, rate: Double) {
        let start = CMTime(seconds: time.seconds, preferredTimescale: 600)
        if player.status == .readyToPlay {
            // The sound is at `start` now, however long the player takes to begin.
            player.setRate(Float(rate), time: start, atHostTime: CMClockGetTime(CMClockGetHostTimeClock()))
        } else {
            // A player that is not ready cannot be started at a set moment, so the sound begins late by however long it takes.
            player.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero)
            player.rate = Float(rate)
        }
        isPlaying = true
        settled = ContinuousClock.now + Self.settling
    }

    func stop() {
        guard isPlaying else { return }
        player.pause()
        isPlaying = false
    }
}
