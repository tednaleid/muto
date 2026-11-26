// ABOUTME: The port for hearing a source's sound in the preview.
// ABOUTME: An adapter plays the sound; the rule for when it plays is Core's soundCue.

@MainActor
public protocol SoundPlayer: AnyObject {
    /// From 0, silent, to 1, the sound as loud as the source has it.
    var volume: Double { get set }
    var heard: HeardSound { get }
    /// Plays from a source time at `rate` times the source's speed, keeping the pitch.
    func play(from time: Time, rate: Double)
    func stop()
}
