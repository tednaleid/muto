// ABOUTME: Tests for choosing a palette from weighted colours.
// ABOUTME: They check the count, exactness for few colours, and that separate clusters each get a colour.

@testable import MutoGIF
import Testing

private func color(_ red: Float, _ green: Float, _ blue: Float, weight: Float = 1) -> WeightedColor {
    WeightedColor(red: red, green: green, blue: blue, weight: weight)
}

@Suite("Palette")
struct PaletteTests {
    @Test("colours that already fit are kept exactly")
    func fewColors() {
        let palette = choosePalette([color(10, 20, 30), color(200, 100, 0), color(0, 0, 0)], maxColors: 4)
        #expect(Set(palette) == [RGB(red: 10, green: 20, blue: 30), RGB(red: 200, green: 100, blue: 0), RGB(red: 0, green: 0, blue: 0)])
    }

    @Test("never more colours than asked for")
    func limit() {
        let ramp = (0..<300).map { (step: Int) -> WeightedColor in
            let green = (step * 7) % 256
            let blue = (step * 13) % 256
            return color(Float(step % 256), Float(green), Float(blue))
        }
        #expect(choosePalette(ramp, maxColors: 16).count <= 16)
        #expect(choosePalette(ramp, maxColors: 255).count <= 255)
    }

    @Test("two separate clusters each get a colour close to them")
    func clusters() {
        let dark = (0..<50).map { color(Float(10 + $0 % 5), 12, 14) }
        let bright = (0..<50).map { color(240, Float(230 + $0 % 5), 235) }
        let palette = choosePalette(dark + bright, maxColors: 2)
        #expect(palette.count == 2)
        #expect(palette.contains { $0.red < 20 && $0.green < 20 })
        #expect(palette.contains { $0.red > 230 && $0.green > 225 })
    }

    @Test("a heavily weighted colour pulls its palette entry towards it")
    func weights() {
        let palette = choosePalette([color(100, 100, 100, weight: 99), color(110, 100, 100, weight: 1)], maxColors: 1)
        #expect(palette == [RGB(red: 100, green: 100, blue: 100)])
    }

    @Test("no colours gives no palette")
    func empty() {
        #expect(choosePalette([], maxColors: 8).isEmpty)
    }
}
