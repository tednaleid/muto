// ABOUTME: Contract tests for caption drawing: where the text lands, how large it is, and that it stays inside the frame.
// ABOUTME: Only what Core Text decides is asserted here; which captions a frame gets is Core's and is tested there.

import Foundation
import MutoAdapters
import MutoCore
import Testing

private let size = PixelSize(width: 200, height: 100)

private func black() -> PixelBuffer {
    PixelBuffer(size: size, bytes: Array(repeating: [0, 0, 0, 255], count: size.pixelCount).flatMap { $0 })!
}

private func caption(_ text: String, x: Double = 0.5, y: Double = 0.5, size: Double = 0.2, color: CaptionColor = .white) -> PlannedCaption {
    PlannedCaption(text: text, range: TimeRange(start: .zero, end: Time(seconds: 1)), x: x, y: y, size: size, color: color)
}

private struct Lit {
    var columns: ClosedRange<Int>
    var rows: ClosedRange<Int>
    var count: Int
}

/// The columns and rows holding a pixel brighter than half in the channel named, and how many such pixels there are.
private func lit(_ buffer: PixelBuffer, channel: Int = 0) -> Lit? {
    var columns: [Int] = []
    var rows: [Int] = []
    for row in 0..<buffer.size.height {
        for column in 0..<buffer.size.width where buffer.bytes[(row * buffer.size.width + column) * 4 + channel] > 127 {
            columns.append(column)
            rows.append(row)
        }
    }
    guard let left = columns.min(), let right = columns.max(), let top = rows.min(), let bottom = rows.max() else { return nil }
    return Lit(columns: left...right, rows: top...bottom, count: columns.count)
}

@Suite("Caption drawing")
struct CaptionDrawingTests {
    @Test("no captions leave the frame as it was")
    func none() throws {
        #expect(try drawCaptions([], on: black()) == black())
    }

    @Test("the text is centred on the caption's position, counted from the top left")
    func position() throws {
        let area = try #require(lit(try drawCaptions([caption("HOME", x: 0.3, y: 0.25)], on: black())))
        #expect(abs(Double(area.columns.lowerBound + area.columns.upperBound) / 2 - 60) < 4)
        #expect(abs(Double(area.rows.lowerBound + area.rows.upperBound) / 2 - 25) < 5)
    }

    @Test("the text's height follows the caption's size as a fraction of the frame's height")
    func height() throws {
        let small = try #require(lit(try drawCaptions([caption("H", size: 0.2)], on: black())))
        let large = try #require(lit(try drawCaptions([caption("H", size: 0.4)], on: black())))
        // A capital letter is about seven tenths of the text's size.
        #expect((12...17).contains(small.rows.count))
        #expect((25...32).contains(large.rows.count))
    }

    @Test("the letters are the caption's colour, inside a black outline")
    func colour() throws {
        let drawn = try drawCaptions([caption("H", size: 0.4, color: CaptionColor(red: 255, green: 0, blue: 0))], on: black())
        #expect(lit(drawn, channel: 0) != nil)
        #expect(lit(drawn, channel: 1) == nil)
        let white = PixelBuffer(size: size, bytes: Array(repeating: 255, count: size.pixelCount * 4))!
        let onWhite = try drawCaptions([caption("H", size: 0.4, color: .white)], on: white)
        #expect(onWhite.bytes.contains(0))
    }

    @Test("dark letters have a white outline")
    func darkLetters() throws {
        #expect(lit(try drawCaptions([caption("H", size: 0.4, color: .black)], on: black())) != nil)
    }

    @Test("text too wide for the frame is wrapped onto more lines")
    func wrapped() throws {
        let one = try #require(lit(try drawCaptions([caption("WORD", size: 0.15)], on: black())))
        let many = try #require(lit(try drawCaptions([caption("WORD WORD WORD WORD WORD WORD WORD", size: 0.15)], on: black())))
        #expect(many.rows.count > one.rows.count * 2)
        #expect(many.columns.upperBound < 200 && many.columns.lowerBound > 0)
    }

    @Test("text placed at an edge is moved to lie inside the frame")
    func keptInside() throws {
        let area = try #require(lit(try drawCaptions([caption("EDGE", x: 1, y: 1)], on: black())))
        let whole = try #require(lit(try drawCaptions([caption("EDGE", x: 0.5, y: 0.5)], on: black())))
        #expect(area.count == whole.count)
        #expect(area.columns.upperBound <= 199 && area.rows.upperBound <= 99)
    }

    @Test("a caption's box holds everything drawn for it, and little more")
    func box() throws {
        let one = caption("Wide words here", x: 0.4, y: 0.3)
        let area = try #require(lit(try drawCaptions([one], on: black())))
        let box = captionBox(of: one, in: size)
        #expect(box.x <= area.columns.lowerBound && box.x + box.width > area.columns.upperBound)
        #expect(box.y <= area.rows.lowerBound && box.y + box.height > area.rows.upperBound)
        #expect(box.width < area.columns.count + 16 && box.height < area.rows.count + 24)
    }
}
