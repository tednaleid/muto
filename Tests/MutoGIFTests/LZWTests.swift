// ABOUTME: Tests for the GIF LZW compressor, checked by decoding its output with the test reader.
// ABOUTME: Lengths are swept because code-width changes and table resets fail at specific lengths.

@testable import MutoGIF
import Testing

/// A fixed sequence of pseudo-random values, the same on every run.
private func values(count: Int, below limit: Int, seed: UInt32 = 12345) -> [UInt8] {
    var state = seed
    return (0..<count).map { _ in
        state = state &* 1_664_525 &+ 1_013_904_223
        return UInt8((state >> 16) % UInt32(limit))
    }
}

private func roundTrip(_ input: [UInt8], minimumCodeSize: Int) throws -> [UInt8] {
    var compressor = LZWCompressor()
    return try lzwDecode(compressor.compress(input, minimumCodeSize: minimumCodeSize), minimumCodeSize: minimumCodeSize)
}

@Suite("LZW compressor")
struct LZWTests {
    @Test("an empty input decodes to nothing")
    func empty() throws {
        #expect(try roundTrip([], minimumCodeSize: 2).isEmpty)
    }

    @Test("every length up to 300 survives, with few colours", arguments: [1, 3])
    func shortLengths(colors: Int) throws {
        for length in 1...300 {
            let input = values(count: length, below: colors + 1)
            #expect(try roundTrip(input, minimumCodeSize: 2) == input, "length \(length)")
        }
    }

    @Test("a long run of one value survives")
    func longRun() throws {
        let input = [UInt8](repeating: 7, count: 50_000)
        #expect(try roundTrip(input, minimumCodeSize: 8) == input)
    }

    @Test("noise long enough to fill the table several times survives")
    func tableResets() throws {
        let input = values(count: 20_000, below: 256)
        #expect(try roundTrip(input, minimumCodeSize: 8) == input)
    }

    @Test("lengths around a full table survive", arguments: [3, 5, 8])
    func aroundFullTable(minimumCodeSize: Int) throws {
        for length in stride(from: 3800, through: 4400, by: 41) {
            let input = values(count: length, below: 1 << minimumCodeSize, seed: UInt32(length))
            #expect(try roundTrip(input, minimumCodeSize: minimumCodeSize) == input, "length \(length)")
        }
    }

    @Test("a compressor can be used again after a run")
    func reuse() throws {
        var compressor = LZWCompressor()
        let first = values(count: 9000, below: 256)
        let second = values(count: 9000, below: 16, seed: 99)
        _ = compressor.compress(first, minimumCodeSize: 8)
        #expect(try lzwDecode(compressor.compress(second, minimumCodeSize: 4), minimumCodeSize: 4) == second)
    }

    @Test("repetitive input is made smaller")
    func compresses() {
        var compressor = LZWCompressor()
        let input = (0..<10_000).map { UInt8($0 % 4) }
        #expect(compressor.compress(input, minimumCodeSize: 2).count < 1000)
    }
}
