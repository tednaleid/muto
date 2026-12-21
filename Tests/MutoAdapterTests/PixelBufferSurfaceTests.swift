// ABOUTME: Contract test for the surfaces the preview shows frames from.
// ABOUTME: The bytes are read back, since a wrong order of them would show only as wrong colors on a screen.

import IOSurface
import MutoAdapters
import MutoCore
import Testing

@Suite("Surfaces")
struct PixelBufferSurfaceTests {
    @Test("a surface holds the frame's pixels in the order the screen reads them, row by row")
    func pixels() throws {
        let bytes: [UInt8] = [10, 20, 30, 255, 40, 50, 60, 255, 70, 80, 90, 255, 11, 21, 31, 255, 41, 51, 61, 255, 71, 81, 91, 255]
        let surface = try #require(PixelBuffer(size: PixelSize(width: 3, height: 2), bytes: bytes)).makeSurface()
        #expect(surface.width == 3 && surface.height == 2)
        surface.lock(options: .readOnly, seed: nil)
        defer { surface.unlock(options: .readOnly, seed: nil) }
        let rows = (0..<2).map { row in
            (0..<12).map { surface.baseAddress.load(fromByteOffset: row * surface.bytesPerRow + $0, as: UInt8.self) }
        }
        #expect(rows == [[30, 20, 10, 255, 60, 50, 40, 255, 90, 80, 70, 255], [31, 21, 11, 255, 61, 51, 41, 255, 91, 81, 71, 255]])
    }
}
