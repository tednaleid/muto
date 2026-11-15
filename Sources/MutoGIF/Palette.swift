// ABOUTME: Chooses the colours of a frame's palette from the colours its pixels have.
// ABOUTME: Median cut (Heckbert, 1982) by greatest spread, then k-means refinement (Lloyd, 1982).

/// A group of colours that will share one palette entry.
private struct ColorBox {
    /// Positions in the ordering array, not in the colour array.
    var range: Range<Int>
    var mean: SIMD3<Float>
    /// The weighted squared distance from the mean, per channel.
    var spread: SIMD3<Float>

    var widestChannel: Int {
        (0..<3).max { spread[$0] < spread[$1] } ?? 0
    }

    var widestSpread: Float {
        spread.max()
    }
}

private func measure(_ colors: [WeightedColor], _ order: [Int], _ range: Range<Int>) -> ColorBox {
    var sum = SIMD3<Float>.zero
    var weight: Float = 0
    for index in order[range] {
        sum += colors[index].value * colors[index].weight
        weight += colors[index].weight
    }
    let mean = sum / weight
    var spread = SIMD3<Float>.zero
    for index in order[range] {
        let difference = colors[index].value - mean
        spread += difference * difference * colors[index].weight
    }
    return ColorBox(range: range, mean: mean, spread: spread * ColorDistance.channelWeights)
}

/// Moves each palette colour to the mean of the colours nearest to it.
private func refine(_ palette: inout [SIMD3<Float>], with colors: [WeightedColor], passes: Int) {
    for _ in 0..<passes {
        var sums = [SIMD3<Float>](repeating: .zero, count: palette.count)
        var weights = [Float](repeating: 0, count: palette.count)
        for color in colors {
            var nearest = 0
            var nearestDistance = Float.infinity
            for (index, candidate) in palette.enumerated() {
                let distance = ColorDistance.squared(color.value, candidate)
                if distance < nearestDistance {
                    nearestDistance = distance
                    nearest = index
                }
            }
            sums[nearest] += color.value * color.weight
            weights[nearest] += color.weight
        }
        for index in palette.indices where weights[index] > 0 {
            palette[index] = sums[index] / weights[index]
        }
    }
}

/// Colours that already fit within `maxColors` are returned unchanged, so an image of few colours stays exact.
func choosePalette(_ colors: [WeightedColor], maxColors: Int, refinementPasses: Int = 2) -> [RGB] {
    guard colors.count > maxColors else { return colors.map(\.value.rgb) }

    var order = Array(colors.indices)
    var boxes = [measure(colors, order, 0..<order.count)]
    while boxes.count < maxColors {
        guard let widest = boxes.indices.max(by: { boxes[$0].widestSpread < boxes[$1].widestSpread }),
              boxes[widest].widestSpread > 0 else { break }
        let box = boxes[widest]
        let channel = box.widestChannel
        let middle = order[box.range].partition { colors[$0].value[channel] >= box.mean[channel] }
        guard middle > box.range.lowerBound, middle < box.range.upperBound else { break }
        boxes[widest] = measure(colors, order, box.range.lowerBound..<middle)
        boxes.append(measure(colors, order, middle..<box.range.upperBound))
    }

    var palette = boxes.map(\.mean)
    refine(&palette, with: colors, passes: refinementPasses)
    return palette.map(\.rgb)
}
