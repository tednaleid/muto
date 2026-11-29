// ABOUTME: Counts the colours of the pixels a frame will draw, as input to palette choice.
// ABOUTME: Few colours are counted exactly; many are grouped into cells of similar colour first.

private func exactColors(of frame: [UInt8], drawing mask: [Bool], limit: Int) -> [WeightedColor]? {
    var counts: [UInt32: Int] = [:]
    for pixel in mask.indices where mask[pixel] {
        let offset = pixel * 4
        let key = UInt32(frame[offset]) << 16 | UInt32(frame[offset + 1]) << 8 | UInt32(frame[offset + 2])
        counts[key, default: 0] += 1
        if counts.count > limit { return nil }
    }
    // In order of colour, so that the same frame gives the same palette in every run.
    return counts.sorted { $0.key < $1.key }.map { key, count in
        WeightedColor(red: Float(key >> 16), green: Float(key >> 8 & 0xFF), blue: Float(key & 0xFF), weight: Float(count))
    }
}

/// Groups colours into cells 8 levels wide per channel and returns each cell's mean colour.
private func groupedColors(of frame: [UInt8], drawing mask: [Bool]) -> [WeightedColor] {
    var sums = [SIMD4<Int64>](repeating: .zero, count: 1 << 15)
    for pixel in mask.indices where mask[pixel] {
        let offset = pixel * 4
        let red = Int64(frame[offset])
        let green = Int64(frame[offset + 1])
        let blue = Int64(frame[offset + 2])
        let cell = Int(red >> 3) << 10 | Int(green >> 3) << 5 | Int(blue >> 3)
        sums[cell] &+= SIMD4(red, green, blue, 1)
    }
    return sums.compactMap { sum in
        guard sum.w > 0 else { return nil }
        let count = Float(sum.w)
        return WeightedColor(red: Float(sum.x) / count, green: Float(sum.y) / count, blue: Float(sum.z) / count, weight: count)
    }
}

/// The colours of the pixels where `mask` is true. `frame` is RGBA.
func weightedColors(of frame: [UInt8], drawing mask: [Bool], exactLimit: Int) -> [WeightedColor] {
    exactColors(of: frame, drawing: mask, limit: exactLimit) ?? groupedColors(of: frame, drawing: mask)
}
