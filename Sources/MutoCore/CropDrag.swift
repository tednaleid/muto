// ABOUTME: The rules for dragging the crop rectangle: moving it, moving an edge or a corner, and holding a shape.
// ABOUTME: Pure functions in source pixels; the view turns pointer movement into pixels and shows the result.

/// The part of the crop rectangle a drag takes hold of.
public enum CropHandle: Equatable, Sendable, CaseIterable {
    case topLeft, top, topRight, left, right, bottomLeft, bottom, bottomRight
    /// The inside of the rectangle, which moves it whole.
    case body

    /// -1 for the left edge, 1 for the right, 0 for neither.
    var horizontal: Int {
        switch self {
        case .topLeft, .left, .bottomLeft: -1
        case .topRight, .right, .bottomRight: 1
        case .top, .bottom, .body: 0
        }
    }

    /// -1 for the top edge, 1 for the bottom, 0 for neither.
    var vertical: Int {
        switch self {
        case .topLeft, .top, .topRight: -1
        case .bottomLeft, .bottom, .bottomRight: 1
        case .left, .right, .body: 0
        }
    }
}

/// The handle within `reach` of a point, the body for a point elsewhere inside the rectangle, or nil outside it.
public func cropHandle(atX x: Double, y: Double, of rect: PixelRect, reach: Double) -> CropHandle? {
    func side(_ position: Double, from start: Int, length: Int) -> Int? {
        let low = Double(start)
        let high = Double(start + length)
        guard position >= low - reach, position <= high + reach else { return nil }
        if abs(position - low) <= reach { return -1 }
        return abs(position - high) <= reach ? 1 : 0
    }
    guard let horizontal = side(x, from: rect.x, length: rect.width),
          let vertical = side(y, from: rect.y, length: rect.height) else { return nil }
    return CropHandle.allCases.first { $0.horizontal == horizontal && $0.vertical == vertical }
}

extension PixelRect {
    /// The largest rectangle of the shape `aspect`, width over height, inside this one and about its middle.
    public func fitted(toAspect aspect: Double) -> PixelRect {
        let fittedWidth = min(Double(width), Double(height) * aspect)
        let newWidth = max(1, Int(fittedWidth.rounded()))
        let newHeight = max(1, min(Int((fittedWidth / aspect).rounded()), height))
        return PixelRect(x: x + (width - newWidth) / 2, y: y + (height - newHeight) / 2, width: newWidth, height: newHeight)
    }
}

/// One drag of the crop rectangle, from the rectangle it began with.
public struct CropDrag: Equatable, Sendable {
    /// No side is dragged shorter than this many pixels.
    public static let minimumSide = 16

    public var start: PixelRect
    public var handle: CropHandle
    /// The size of the source frame, which the rectangle stays inside.
    public var frame: PixelSize
    /// Width over height, when the rectangle's shape is held.
    public var aspect: Double?

    public init(start: PixelRect, handle: CropHandle, frame: PixelSize, aspect: Double?) {
        self.start = start
        self.handle = handle
        self.frame = frame
        self.aspect = aspect
    }

    /// The rectangle after the pointer has moved by `dx` and `dy` pixels since the drag began.
    public func rect(movedBy dx: Int, _ dy: Int) -> PixelRect {
        if handle == .body {
            return PixelRect(
                x: min(max(start.x + dx, 0), frame.width - start.width), y: min(max(start.y + dy, 0), frame.height - start.height),
                width: start.width, height: start.height
            )
        }
        if let aspect, aspect > 0 { return held(aspect, dx, dy) }
        let across = Self.moved(handle.horizontal, by: dx, from: start.x, length: start.width, within: frame.width)
        let down = Self.moved(handle.vertical, by: dy, from: start.y, length: start.height, within: frame.height)
        return PixelRect(x: across.lowerBound, y: down.lowerBound, width: across.count, height: down.count)
    }

    /// One side of the rectangle after its low edge (-1) or high edge (1) has moved, kept inside the frame.
    private static func moved(_ edge: Int, by distance: Int, from start: Int, length: Int, within frame: Int) -> Range<Int> {
        let least = min(minimumSide, frame)
        var low = start
        var high = start + length
        if edge == -1 { low = min(max(low + distance, 0), high - least) }
        if edge == 1 { high = max(min(high + distance, frame), low + least) }
        return low..<high
    }

    /// The rectangle with its shape held. A corner leaves the opposite corner where it is and follows the larger
    /// of the two movements; an edge grows the other side about its middle.
    private func held(_ aspect: Double, _ dx: Int, _ dy: Int) -> PixelRect {
        let wantedWidth = Double(start.width + handle.horizontal * dx)
        let wantedHeight = Double(start.height + handle.vertical * dy)
        var width = switch (handle.horizontal, handle.vertical) {
        case (0, _): wantedHeight * aspect
        case (_, 0): wantedWidth
        default: max(wantedWidth, wantedHeight * aspect)
        }
        let roomAcross = Self.room(handle.horizontal, from: start.x, length: start.width, within: frame.width)
        let roomDown = Self.room(handle.vertical, from: start.y, length: start.height, within: frame.height)
        width = max(width, Double(Self.minimumSide) * max(aspect, 1))
        width = min(width, roomAcross, roomDown * aspect)
        let newWidth = max(1, Int(width.rounded()))
        let newHeight = max(1, min(Int((width / aspect).rounded()), Int(roomDown)))
        return PixelRect(
            x: Self.origin(handle.horizontal, from: start.x, length: start.width, to: newWidth, within: frame.width),
            y: Self.origin(handle.vertical, from: start.y, length: start.height, to: newHeight, within: frame.height),
            width: newWidth, height: newHeight
        )
    }

    /// The most a side may measure when its low edge (-1) or high edge (1) moves, or when it grows about its middle (0).
    private static func room(_ edge: Int, from start: Int, length: Int, within frame: Int) -> Double {
        let middle = Double(start) + Double(length) / 2
        switch edge {
        case -1: return Double(start + length)
        case 1: return Double(frame - start)
        default: return 2 * min(middle, Double(frame) - middle)
        }
    }

    /// Where a side of a new length starts when its low edge (-1) or high edge (1) moved, or it grew about its middle (0).
    private static func origin(_ edge: Int, from start: Int, length: Int, to newLength: Int, within frame: Int) -> Int {
        let origin = switch edge {
        case -1: start + length - newLength
        case 1: start
        default: Int((Double(start) + Double(length) / 2 - Double(newLength) / 2).rounded())
        }
        return min(max(origin, 0), frame - newLength)
    }
}
