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
