// ABOUTME: Tests for PixelSize and PixelBuffer.
// ABOUTME: Covers the rule that a buffer's byte count must match its size.

import MutoCore
import Testing

@Suite("PixelBuffer")
struct PixelBufferTests {
    @Test("a buffer holds four bytes for each pixel")
    func matchingByteCount() throws {
        let size = PixelSize(width: 3, height: 2)
        let buffer = try #require(PixelBuffer(size: size, bytes: Array(repeating: 255, count: 24)))
        #expect(buffer.size == size)
        #expect(buffer.bytes.count == 24)
    }

    @Test("a byte count that does not match the size is rejected")
    func mismatchedByteCount() {
        let size = PixelSize(width: 3, height: 2)
        #expect(PixelBuffer(size: size, bytes: Array(repeating: 0, count: 23)) == nil)
        #expect(PixelBuffer(size: size, bytes: []) == nil)
    }

    @Test("a size that is not positive is rejected")
    func nonPositiveSize() {
        #expect(PixelBuffer(size: PixelSize(width: 0, height: 2), bytes: []) == nil)
        #expect(PixelBuffer(size: PixelSize(width: -1, height: -1), bytes: Array(repeating: 0, count: 4)) == nil)
    }
}

@Suite("PixelSize")
struct PixelSizeTests {
    @Test("a size is scaled down to fit, keeping its shape")
    func scaledDown() {
        #expect(PixelSize(width: 1920, height: 1080).scaled(toFit: 960) == PixelSize(width: 960, height: 540))
        #expect(PixelSize(width: 1080, height: 1920).scaled(toFit: 960) == PixelSize(width: 540, height: 960))
    }

    @Test("a size that already fits is unchanged")
    func alreadyFits() {
        #expect(PixelSize(width: 640, height: 360).scaled(toFit: 960) == PixelSize(width: 640, height: 360))
    }

    @Test("no side is scaled to nothing")
    func neverZero() {
        #expect(PixelSize(width: 4000, height: 1).scaled(toFit: 100) == PixelSize(width: 100, height: 1))
    }
}
