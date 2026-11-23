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

public func validate(_ project: Project, source: SourceInfo, timing: TimingModel) -> [Problem] {
    var problems: [Problem] = []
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
    if !speedRange.contains(project.speed) {
        problems.append(Problem(severity: .error, keyPath: "timeline.speed", message: "must be from 0.25 to 4"))
    }
    if !(1...100).contains(project.quality) {
        problems.append(Problem(severity: .error, keyPath: "export.quality", message: "must be from 1 to 100"))
    }
    return problems + frameRateProblems(project.fps, source: source, timing: timing) + outputSizeProblems(project, frame: source.pixelSize)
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
