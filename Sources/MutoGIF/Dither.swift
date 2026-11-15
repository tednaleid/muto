// ABOUTME: Turns a frame's pixels into palette indices, spreading each pixel's colour error to its neighbours.
// ABOUTME: Error diffusion after Floyd and Steinberg (1976), scanning alternate rows in opposite directions.

import MutoCore

/// Finds the palette entry closest to a colour, remembering answers for colours it has seen.
struct NearestColor {
    private let palette: [SIMD3<Int32>]
    private let exact: [RGB: Int]
    /// Indexed by the top six bits of each channel. -1 means not yet looked up.
    private var remembered = [Int16](repeating: -1, count: 1 << 18)

    init(palette: [RGB]) {
        self.palette = palette.map(\.vector)
        exact = Dictionary(palette.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { first, _ in first })
    }

    func color(at index: Int) -> SIMD3<Int32> {
        palette[index]
    }

    /// `color` has each channel within 0...255.
    mutating func index(for color: SIMD3<Int32>) -> Int {
        if let index = exact[RGB(red: UInt8(color.x), green: UInt8(color.y), blue: UInt8(color.z))] { return index }
        let key = Int(color.x >> 2) << 12 | Int(color.y >> 2) << 6 | Int(color.z >> 2)
        if remembered[key] >= 0 { return Int(remembered[key]) }
        var nearest = 0
        var nearestDistance = Int32.max
        for (index, candidate) in palette.enumerated() {
            let distance = ColorDistance.squared(color, candidate)
            if distance < nearestDistance {
                nearestDistance = distance
                nearest = index
            }
        }
        remembered[key] = Int16(nearest)
        return nearest
    }
}

/// Indices for the pixels inside `region`, row by row. A pixel the region does not draw gets `transparentIndex`.
/// `strength` is the share of each pixel's error passed on, in sixteenths: 16 is full dithering, 0 is none.
func indexPixels(
    of frame: PixelBuffer, region: ChangedRegion, nearest: inout NearestColor, transparentIndex: UInt8?, strength: Int32
) -> [UInt8] {
    var indices = [UInt8](repeating: transparentIndex ?? 0, count: region.width * region.height)
    // Error waiting to be added to each pixel of this row and the next, in 1/256 of a level, with one spare entry at each end.
    var thisRow = [SIMD3<Int32>](repeating: .zero, count: region.width + 2)
    var nextRow = thisRow
    let white = SIMD3<Int32>(repeating: 255)
    let bytes = frame.bytes

    for row in 0..<region.height {
        let forward = row.isMultiple(of: 2) ? 1 : -1
        for step in 0..<region.width {
            let column = forward == 1 ? step : region.width - 1 - step
            let pixel = (region.top + row) * frame.size.width + region.left + column
            guard region.mask[pixel] else { continue }
            let source = SIMD3(Int32(bytes[pixel * 4]), Int32(bytes[pixel * 4 + 1]), Int32(bytes[pixel * 4 + 2]))
            let wanted = (source &+ thisRow[column + 1] / 256).clamped(lowerBound: .zero, upperBound: white)
            let chosen = nearest.index(for: wanted)
            indices[row * region.width + column] = UInt8(chosen)

            let error = (wanted &- nearest.color(at: chosen)) &* strength
            thisRow[column + 1 + forward] &+= error &* 7
            nextRow[column + 1 - forward] &+= error &* 3
            nextRow[column + 1] &+= error &* 5
            nextRow[column + 1 + forward] &+= error
        }
        swap(&thisRow, &nextRow)
        for column in nextRow.indices { nextRow[column] = .zero }
    }
    return indices
}
