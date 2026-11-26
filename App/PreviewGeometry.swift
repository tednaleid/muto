// ABOUTME: Where a frame lies inside the preview's area, for the overlays drawn over it.
// ABOUTME: The preview image is fitted the same way, so an overlay's points line up with the frame's pixels.

import CoreGraphics
import MutoCore

/// The rectangle of a frame of `size` fitted into `area`, keeping its shape, in the middle.
/// It is shown at no more than `largestScale` points for each pixel, when one is given.
func fittedRect(of size: PixelSize, in area: CGSize, largestScale: Double? = nil) -> CGRect {
    let fitting = min(area.width / Double(max(size.width, 1)), area.height / Double(max(size.height, 1)))
    let scale = min(fitting, largestScale ?? fitting)
    let fitted = CGSize(width: Double(size.width) * scale, height: Double(size.height) * scale)
    return CGRect(x: (area.width - fitted.width) / 2, y: (area.height - fitted.height) / 2, width: fitted.width, height: fitted.height)
}
