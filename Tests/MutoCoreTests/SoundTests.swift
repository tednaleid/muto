// ABOUTME: Tests for the rule that keeps a source's sound in step with the frames played in the preview.
// ABOUTME: Covers starting, carrying on, pulling drifted sound back, and silence while frames run backward.

import MutoCore
import Testing

private func time(_ seconds: Double) -> Time {
    Time(seconds: seconds)
}

@Suite("Sound")
struct SoundTests {
    @Test("sound starts at the frame's time when none is playing")
    func starts() {
        #expect(soundCue(previous: nil, current: time(3), heard: .silent, speed: 1, sourceFrame: 0.04) == .start(time(3)))
    }

    @Test("sound that is near the frame's time carries on")
    func carriesOn() {
        #expect(soundCue(previous: time(2.9), current: time(3), heard: .at(time(3.05)), speed: 1, sourceFrame: 0.04) == .carryOn)
    }

    @Test("sound that has only just started carries on until its time is known")
    func settling() {
        #expect(soundCue(previous: time(2.9), current: time(3), heard: .starting, speed: 1, sourceFrame: 0.04) == .carryOn)
    }

    @Test("sound that has drifted from the frame's time, or is the far side of a cut, starts again at the frame's time")
    func drifted() {
        #expect(soundCue(previous: time(2.9), current: time(3), heard: .at(time(3.2)), speed: 1, sourceFrame: 0.04) == .start(time(3)))
        #expect(soundCue(previous: time(2.9), current: time(8), heard: .at(time(3)), speed: 1, sourceFrame: 0.04) == .start(time(8)))
    }

    @Test("more drift is allowed in source time at a higher speed, and one source frame is always allowed")
    func allowance() {
        #expect(soundCue(previous: time(2.9), current: time(3), heard: .at(time(3.15)), speed: 2, sourceFrame: 0.04) == .carryOn)
        #expect(soundCue(previous: time(2.9), current: time(3), heard: .at(time(3.05)), speed: 0.25, sourceFrame: 0.04) == .carryOn)
        #expect(soundCue(previous: time(2.9), current: time(3), heard: .at(time(3.07)), speed: 0.25, sourceFrame: 0.04) == .start(time(3)))
    }

    @Test("frames that run backward are silent, and a frame shown twice is not backward")
    func backward() {
        #expect(soundCue(previous: time(3), current: time(2.9), heard: .at(time(3)), speed: 1, sourceFrame: 0.04) == .silent)
        #expect(soundCue(previous: time(3), current: time(3), heard: .at(time(3.02)), speed: 1, sourceFrame: 0.04) == .carryOn)
    }
}
