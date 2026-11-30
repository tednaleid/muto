// ABOUTME: Zoom regions and the viewport they give at each source time: rules 15 to 21 of docs/PROJECT_FORMAT.md.
// ABOUTME: A viewport is a rectangle of the source frame in fractional pixels, and a pure function of the regions, the crop and the time.

/// A range of source time during which a smaller part of the crop is shown.
public struct ZoomRegion: Equatable, Codable, Sendable {
    public var range: TimeRange
    /// How many times larger than in the whole crop things are shown, 1 or more.
    public var scale: Double
    /// The center of the viewport, as fractions of the crop from its top left.
    public var centerX: Double
    public var centerY: Double
    /// Seconds of source time that the transition at each end takes.
    public var ease: Double

    public static let defaultEase = 0.4

    public init(range: TimeRange, scale: Double, centerX: Double = 0.5, centerY: Double = 0.5, ease: Double = ZoomRegion.defaultEase) {
        self.range = range
        self.scale = scale
        self.centerX = centerX
        self.centerY = centerY
        self.ease = ease
    }

    /// The region's viewport once it has eased in: the crop's size divided by the scale, centered at the center,
    /// then moved the least distance that brings it inside the crop.
    public func viewport(in crop: PixelRect) -> Viewport {
        let width = Double(crop.width) / max(scale, 1)
        let height = Double(crop.height) / max(scale, 1)
        let x = min(max(centerX * Double(crop.width) - width / 2, 0), Double(crop.width) - width)
        let y = min(max(centerY * Double(crop.height) - height / 2, 0), Double(crop.height) - height)
        return Viewport(x: Double(crop.x) + x, y: Double(crop.y) + y, width: width, height: height)
    }
}

/// The part of the source frame shown in one output frame, in source pixels from the frame's top left. It is not rounded to whole pixels.
public struct Viewport: Equatable, Codable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(_ rect: PixelRect) {
        self.init(x: Double(rect.x), y: Double(rect.y), width: Double(rect.width), height: Double(rect.height))
    }

    /// This viewport as fractions of `frame`, measured from the frame's top left.
    public func asFractions(of frame: PixelRect) -> Viewport {
        let width = Double(max(frame.width, 1))
        let height = Double(max(frame.height, 1))
        return Viewport(x: (x - Double(frame.x)) / width, y: (y - Double(frame.y)) / height, width: self.width / width, height: self.height / height)
    }

    /// The viewport `amount` of the way from this one to `other`, its corner and size moving together.
    func eased(to other: Viewport, amount: Double) -> Viewport {
        func between(_ from: Double, _ target: Double) -> Double { from + (target - from) * amount }
        return Viewport(
            x: between(x, other.x), y: between(y, other.y), width: between(width, other.width), height: between(height, other.height)
        )
    }
}

/// A plan's zoom regions, in order of time, with the crop they are inside.
public struct PlannedZoom: Equatable, Codable, Sendable {
    /// The crop, or the whole source frame when there is no crop.
    public var frame: PixelRect
    public var regions: [ZoomRegion]

    public init(frame: PixelRect, regions: [ZoomRegion]) {
        self.frame = frame
        self.regions = regions.sorted { $0.range.start < $1.range.start }
    }

    /// The viewport of a frame sampled at `sourceTime`, or nil when it is the whole crop.
    public func viewport(at sourceTime: Time) -> Viewport? {
        guard let index = regions.firstIndex(where: { $0.range.contains(sourceTime) }) else { return nil }
        let region = regions[index]
        let whole = Viewport(frame)
        let target = region.viewport(in: frame)
        // The region before, when this one begins where it ends, hands its viewport on without easing out.
        let before = index > 0 && regions[index - 1].range.end == region.range.start ? regions[index - 1] : nil
        let handsOn = index + 1 < regions.count && regions[index + 1].range.start == region.range.end
        let transition = min(region.ease, region.range.duration.seconds / 2)
        let sinceStart = sourceTime.seconds - region.range.start.seconds
        let untilEnd = region.range.end.seconds - sourceTime.seconds
        let viewport: Viewport
        if sinceStart < transition {
            viewport = (before?.viewport(in: frame) ?? whole).eased(to: target, amount: smoothstep(sinceStart / transition))
        } else if !handsOn, untilEnd < transition {
            viewport = whole.eased(to: target, amount: smoothstep(untilEnd / transition))
        } else {
            viewport = target
        }
        return viewport == whole ? nil : viewport
    }
}

/// The zoom regions of a project as a plan carries them, or nil when it has none.
public func plannedZoom(of project: Project, in source: SourceInfo) -> PlannedZoom? {
    let whole = PixelRect(x: 0, y: 0, width: source.pixelSize.width, height: source.pixelSize.height)
    return project.zoom.isEmpty ? nil : PlannedZoom(frame: project.crop ?? whole, regions: project.zoom)
}

private func smoothstep(_ amount: Double) -> Double {
    amount * amount * (3 - 2 * amount)
}

func zoomProblems(of project: Project, source: SourceInfo, frame: PixelSize, output: PixelSize?) -> [Problem] {
    // A region that begins before an earlier one ends overlaps it. Regions are judged in order of time and reported in the project's order.
    var overlapping: Set<Int> = []
    var previousEnd: Time?
    for (index, region) in zip(project.zoom.indices, project.zoom).sorted(by: { $0.1.range.start < $1.1.range.start }) where !region.range.isEmpty {
        if let previousEnd, region.range.start < previousEnd { overlapping.insert(index) }
        previousEnd = max(previousEnd ?? region.range.end, region.range.end)
    }
    var problems: [Problem] = []
    for (index, region) in project.zoom.enumerated() {
        let keyPath = "zoom[\(index)]"
        if region.range.isEmpty {
            problems.append(Problem(severity: .error, keyPath: keyPath, message: "the end must be after the start"))
        } else if overlapping.contains(index) {
            problems.append(Problem(severity: .error, keyPath: keyPath, message: "overlaps the zoom region before it"))
        } else if region.range.start >= source.duration || region.range.end <= .zero {
            problems.append(Problem(severity: .warning, keyPath: keyPath, message: "lies outside the source and is never shown"))
        }
        if !(0...1).contains(region.centerX) || !(0...1).contains(region.centerY) {
            problems.append(Problem(severity: .error, keyPath: keyPath + ".center", message: "must be from 0 to 1 in x and in y"))
        }
        if region.ease < 0 {
            problems.append(Problem(severity: .error, keyPath: keyPath + ".ease", message: "must be 0 or more"))
        }
        if region.scale < 1 {
            problems.append(Problem(severity: .error, keyPath: keyPath + ".scale", message: "must be 1 or more"))
        } else if let output, Double(frame.width) / region.scale < Double(output.width) - 0.5 {
            let shown = Int((Double(frame.width) / region.scale).rounded())
            problems.append(Problem(
                severity: .warning, keyPath: keyPath + ".scale", message: "enlarges \(shown) source pixels to \(output.width), so its frames are soft"
            ))
        }
    }
    return problems
}
