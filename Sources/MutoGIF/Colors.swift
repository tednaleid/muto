// ABOUTME: The colour types the encoder works in, and how far apart two colours look.
// ABOUTME: Channel order in every vector is red, green, blue.

struct RGB: Hashable, Sendable {
    var red: UInt8
    var green: UInt8
    var blue: UInt8

    var vector: SIMD3<Int32> {
        SIMD3(Int32(red), Int32(green), Int32(blue))
    }
}

/// A colour and how many pixels have it.
struct WeightedColor {
    var value: SIMD3<Float>
    var weight: Float

    init(value: SIMD3<Float>, weight: Float) {
        self.value = value
        self.weight = weight
    }

    init(red: Float, green: Float, blue: Float, weight: Float) {
        self.init(value: SIMD3(red, green, blue), weight: weight)
    }
}

enum ColorDistance {
    /// The eye is most sensitive to green and least to blue.
    static let channelWeights = SIMD3<Float>(3, 4, 2)
    static let integerChannelWeights = SIMD3<Int32>(3, 4, 2)

    static func squared(_ first: SIMD3<Float>, _ second: SIMD3<Float>) -> Float {
        let difference = first - second
        return (difference * difference * channelWeights).sum()
    }

    static func squared(_ first: SIMD3<Int32>, _ second: SIMD3<Int32>) -> Int32 {
        let difference = first &- second
        return (difference &* difference &* integerChannelWeights).wrappedSum()
    }
}

extension SIMD3<Float> {
    var rgb: RGB {
        let clamped = rounded(.toNearestOrAwayFromZero).clamped(lowerBound: .zero, upperBound: SIMD3(repeating: 255))
        return RGB(red: UInt8(clamped.x), green: UInt8(clamped.y), blue: UInt8(clamped.z))
    }
}
