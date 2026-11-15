// ABOUTME: Tests for how the quality setting maps to the encoder's behaviour.
// ABOUTME: The two anchor values were chosen by measurement against gifski; see docs/bakeoff.md.

@testable import MutoGIF
import Testing

@Suite("Quality tuning")
struct TuningTests {
    @Test("quality 100 still leaves alone changes too small to see")
    func best() {
        #expect(Tuning(quality: 100).changeThreshold == 2)
        #expect(Tuning(quality: 100).ditherStrength == 16)
    }

    @Test("quality 90 is the measured match for gifski's size at quality 90")
    func standard() {
        #expect(Tuning(quality: 90).changeThreshold == 6)
    }

    @Test("lower quality never redraws more readily or dithers more strongly")
    func monotonic() {
        let levels = (1...100).map { Tuning(quality: $0) }
        for (lower, higher) in zip(levels, levels.dropFirst()) {
            #expect(lower.changeThreshold >= higher.changeThreshold)
            #expect(lower.ditherStrength <= higher.ditherStrength)
        }
    }

    @Test("quality outside 1 to 100 is treated as the nearest end")
    func clamped() {
        #expect(Tuning(quality: 500) == Tuning(quality: 100))
        #expect(Tuning(quality: -3) == Tuning(quality: 1))
    }
}
