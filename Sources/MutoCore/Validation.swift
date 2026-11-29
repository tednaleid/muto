// ABOUTME: Validation of a project against its source and output format.
// ABOUTME: A pure function that reports every problem at once, each with the key path that caused it.

public struct Problem: Equatable, Sendable {
    public enum Severity: Equatable, Sendable {
        /// The project cannot be rendered.
        case error
        case warning
    }

    public var severity: Severity
    public var keyPath: String
    public var message: String

    public init(severity: Severity, keyPath: String, message: String) {
        self.severity = severity
        self.keyPath = keyPath
        self.message = message
    }
}

public struct ValidationFailure: Error, Equatable {
    public var problems: [Problem]
}

/// The speeds a project may have.
public let speedRange = 0.25...4.0

func describe(_ number: Double) -> String {
    number == number.rounded() ? String(Int(number)) : String(number)
}

/// Every place in the project that holds a number that is not finite.
private func nonFiniteProblems(of project: Project) -> [Problem] {
    let style = project.captionStyle
    var places: [(keyPath: String, numbers: [Double?])] = [
        ("timeline.speed", [project.speed]), ("export.scale", [project.scale]), ("caption_style", [style.x, style.y, style.size])
    ]
    if case .fixed(let fps) = project.fps { places.append(("export.fps", [fps])) }
    for (index, segment) in (project.segments ?? []).enumerated() {
        places.append(("timeline.segments[\(index)]", [segment.start.seconds, segment.end.seconds]))
    }
    for (index, region) in project.zoom.enumerated() {
        let range = region.range
        places.append(("zoom[\(index)]", [range.start.seconds, range.end.seconds, region.scale, region.centerX, region.centerY, region.ease]))
    }
    for (index, caption) in project.captions.enumerated() {
        places.append(("captions[\(index)]", [caption.range.start.seconds, caption.range.end.seconds, caption.x, caption.y, caption.size]))
    }
    return places.filter { $0.numbers.contains { $0?.isFinite == false } }
        .map { Problem(severity: .error, keyPath: $0.keyPath, message: "holds a number that is not finite") }
}

public func validate(_ project: Project, source: SourceInfo, timing: TimingModel) -> [Problem] {
    // Nothing else can be judged of a project with such a number in it.
    var problems = nonFiniteProblems(of: project)
    guard problems.isEmpty else { return problems }
    let segments = project.segments ?? []
    let indexed = zip(segments.indices, segments).sorted { $0.1.start < $1.1.start }
    var previousEnd: Time?
    for (index, segment) in indexed {
        let keyPath = "timeline.segments[\(index)]"
        if segment.isEmpty {
            problems.append(Problem(severity: .error, keyPath: keyPath, message: "the end must be after the start"))
            continue
        }
        if let previousEnd, segment.start < previousEnd {
            problems.append(Problem(severity: .error, keyPath: keyPath, message: "overlaps the segment before it"))
        } else if segment.start >= source.duration || segment.end <= .zero {
            problems.append(Problem(severity: .warning, keyPath: keyPath, message: "lies outside the source and is ignored"))
        }
        previousEnd = max(previousEnd ?? segment.end, segment.end)
    }
    if project.segments != nil, !problems.contains(where: { $0.severity == .error }), normalizedSegments(of: project, in: source).isEmpty {
        problems.append(Problem(severity: .error, keyPath: "timeline.segments", message: "keep no part of the source"))
    }
    if !speedRange.contains(project.speed) {
        problems.append(Problem(severity: .error, keyPath: "timeline.speed", message: "must be from 0.25 to 4"))
    }
    if !(1...100).contains(project.quality) {
        problems.append(Problem(severity: .error, keyPath: "export.quality", message: "must be from 1 to 100"))
    }
    let crop = cropProblems(project.crop, frame: source.pixelSize)
    // A crop that cannot be used gives no shape to hold a width and height to.
    let frame = crop.isEmpty ? frameSize(of: project, in: source) : source.pixelSize
    let size = outputSizeProblems(project, frame: frame)
    // An output size that cannot be used gives nothing to measure a viewport against.
    let output = crop.isEmpty && !size.contains { $0.severity == .error } ? outputSize(of: project, frame: frame) : nil
    return problems + frameRateProblems(project.fps, source: source, timing: timing) + crop + size
        + zoomProblems(of: project, source: source, frame: frame, output: output) + captionProblems(of: project, source: source)
}

private func cropProblems(_ crop: PixelRect?, frame: PixelSize) -> [Problem] {
    guard let crop else { return [] }
    if crop.width <= 0 || crop.height <= 0 {
        return [Problem(severity: .error, keyPath: "frame.crop", message: "must have a width and height greater than zero")]
    }
    if crop.x < 0 || crop.y < 0 || crop.x + crop.width > frame.width || crop.y + crop.height > frame.height {
        return [Problem(severity: .error, keyPath: "frame.crop", message: "must lie inside the frame, \(frame.width) by \(frame.height)")]
    }
    return []
}

private func frameRateProblems(_ rate: FrameRate?, source: SourceInfo, timing: TimingModel) -> [Problem] {
    var problems: [Problem] = []
    switch rate {
    case .fixed(let fps):
        if let maximum = timing.maximumFrameRate, fps > maximum {
            problems.append(Problem(
                severity: .error, keyPath: "export.fps",
                message: "\(describe(fps)) fps is above the maximum of \(describe(maximum)) for this format"
            ))
        }
        if fps <= 0 {
            problems.append(Problem(severity: .error, keyPath: "export.fps", message: "must be greater than zero"))
        }
    case .source:
        if source.frameDurations == nil {
            problems.append(Problem(severity: .error, keyPath: "export.fps", message: "\"source\" needs a GIF source"))
        }
    case nil:
        break
    }
    return problems
}
