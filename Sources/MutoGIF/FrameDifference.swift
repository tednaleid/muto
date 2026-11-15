// ABOUTME: Finds which pixels of a frame differ from what the viewer already sees.
// ABOUTME: Only those are drawn; the rest stay as they are, which keeps still areas still and the file small.

import MutoCore

struct ChangedRegion {
    /// One entry per pixel of the whole frame: true where the pixel must be drawn.
    var mask: [Bool]
    var left: Int
    var top: Int
    var width: Int
    var height: Int
    /// True when every pixel inside the rectangle must be drawn, so no transparent index is needed.
    var isSolid: Bool
}

/// `reference` holds, for each pixel, the source colour it had when it was last drawn. Both are RGBA.
/// Comparing with that, and not with the frame before, stops slow changes from going unnoticed.
/// Returns nil when nothing differs by more than `threshold` in any channel.
func changedRegion(of frame: [UInt8], against reference: [UInt8]?, size: PixelSize, threshold: Int) -> ChangedRegion? {
    guard let reference else {
        return ChangedRegion(
            mask: [Bool](repeating: true, count: size.pixelCount), left: 0, top: 0, width: size.width, height: size.height, isSolid: true
        )
    }
    var mask = [Bool](repeating: false, count: size.pixelCount)
    var changedCount = 0
    var minX = size.width
    var maxX = -1
    var minY = size.height
    var maxY = -1
    for y in 0..<size.height {
        for x in 0..<size.width {
            let pixel = y * size.width + x
            let offset = pixel * 4
            let differs = (0..<3).contains { abs(Int(frame[offset + $0]) - Int(reference[offset + $0])) > threshold }
            guard differs else { continue }
            mask[pixel] = true
            changedCount += 1
            minX = min(minX, x)
            maxX = max(maxX, x)
            minY = min(minY, y)
            maxY = max(maxY, y)
        }
    }
    guard changedCount > 0 else { return nil }
    let width = maxX - minX + 1
    let height = maxY - minY + 1
    return ChangedRegion(mask: mask, left: minX, top: minY, width: width, height: height, isSolid: changedCount == width * height)
}
