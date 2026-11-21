// ABOUTME: The size at which the preview shows a source frame, in points.
// ABOUTME: One source pixel per screen pixel when that fits, and smaller with the same shape when it does not.

import Foundation

/// A size in points, the unit of window layout. A point is `displayScale` screen pixels wide.
public struct PointSize: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

public enum PreviewFit {
    /// The size at which `source` shows one source pixel per screen pixel, scaled down to fit inside `limit`.
    public static func pointSize(of source: PixelSize, displayScale: Double, limit: PointSize) -> PointSize {
        guard source.width > 0, source.height > 0, displayScale > 0 else { return PointSize(width: 0, height: 0) }
        let width = Double(source.width) / displayScale
        let height = Double(source.height) / displayScale
        let factor = min(1, limit.width / width, limit.height / height)
        return PointSize(width: width * factor, height: height * factor)
    }

    /// Screen pixels per source pixel when `source` is fitted into `area`, keeping its shape. 1 is full size.
    public static func scale(of source: PixelSize, shownIn area: PointSize, displayScale: Double) -> Double {
        guard source.width > 0, source.height > 0 else { return 0 }
        return min(area.width / Double(source.width), area.height / Double(source.height)) * displayScale
    }
}
