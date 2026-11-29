// ABOUTME: Contract tests for resampling a part of a frame with Core Graphics, which is how a viewport is cut from a frame.
// ABOUTME: They check that the part named, measured from the top left, is the part that comes back.

import MutoAdapters
import MutoCore
import Testing

/// An 8 by 8 frame whose quarters are red and green on top, and blue and white underneath.
private func quarters() -> PixelBuffer {
    var bytes: [UInt8] = []
    for row in 0..<8 {
        for column in 0..<8 {
            switch (row < 4, column < 4) {
            case (true, true): bytes += [255, 0, 0, 255]
            case (true, false): bytes += [0, 255, 0, 255]
            case (false, true): bytes += [0, 0, 255, 255]
            case (false, false): bytes += [255, 255, 255, 255]
            }
        }
    }
    return PixelBuffer(size: PixelSize(width: 8, height: 8), bytes: bytes)!
}

private func pixel(_ buffer: PixelBuffer, column: Int, row: Int) -> [UInt8] {
    let offset = (row * buffer.size.width + column) * 4
    return Array(buffer.bytes[offset..<offset + 3])
}

@Suite("Resampling a part of a frame")
struct ResamplingTests {
    @Test("a part at the frame's own scale is those pixels", arguments: [
        (Viewport(x: 0, y: 0, width: 4, height: 4), [UInt8(255), 0, 0]),
        (Viewport(x: 4, y: 0, width: 4, height: 4), [0, 255, 0]),
        (Viewport(x: 0, y: 4, width: 4, height: 4), [0, 0, 255]),
        (Viewport(x: 4, y: 4, width: 4, height: 4), [255, 255, 255])
    ])
    func part(part: Viewport, color: [UInt8]) throws {
        let cut = try quarters().resampled(part: part, to: PixelSize(width: 4, height: 4))
        #expect(cut.size == PixelSize(width: 4, height: 4))
        for corner in [(0, 0), (3, 0), (0, 3), (3, 3)] {
            #expect(pixel(cut, column: corner.0, row: corner.1) == color)
        }
    }

    @Test("a part is enlarged to the size asked for, and may lie between pixels")
    func enlarged() throws {
        let cut = try quarters().resampled(part: Viewport(x: 2.5, y: 2.5, width: 3, height: 3), to: PixelSize(width: 12, height: 12))
        #expect(cut.size == PixelSize(width: 12, height: 12))
        #expect(pixel(cut, column: 1, row: 1) == [255, 0, 0])
        #expect(pixel(cut, column: 10, row: 1) == [0, 255, 0])
        #expect(pixel(cut, column: 1, row: 10) == [0, 0, 255])
        #expect(pixel(cut, column: 10, row: 10) == [255, 255, 255])
    }
}
