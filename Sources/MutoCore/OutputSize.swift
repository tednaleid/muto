// ABOUTME: The planner's output size rule: a project's width, height or scale applied to the frame's size.
// ABOUTME: The shape of the frame is always kept; see rule 14 in docs/PROJECT_FORMAT.md.

/// The size of the output for a frame of size `frame`. The project must have passed validation.
func outputSize(of project: Project, frame: PixelSize) -> PixelSize {
    let aspect = Double(frame.width) / Double(max(frame.height, 1))
    func whole(_ value: Double) -> Int { max(1, Int(value.rounded())) }
    switch (project.width, project.height, project.scale) {
    case (let width?, let height?, _):
        return PixelSize(width: width, height: height)
    case (let width?, nil, _):
        return PixelSize(width: width, height: whole(Double(width) / aspect))
    case (nil, let height?, _):
        return PixelSize(width: whole(Double(height) * aspect), height: height)
    case (nil, nil, let scale?):
        return PixelSize(width: whole(Double(frame.width) * scale), height: whole(Double(frame.height) * scale))
    case (nil, nil, nil):
        return frame
    }
}

/// The most pixels a GIF can have along a side.
public let largestOutputSide = 65535

func outputSizeProblems(_ project: Project, frame: PixelSize) -> [Problem] {
    var problems: [Problem] = []
    func error(_ key: String, _ message: String) {
        problems.append(Problem(severity: .error, keyPath: "export.\(key)", message: message))
    }
    let tooLarge = "gives an output larger than a GIF can be, \(largestOutputSide) pixels along a side"
    if let width = project.width, width <= 0 { error("width", "must be greater than zero") }
    if let height = project.height, height <= 0 { error("height", "must be greater than zero") }
    if let width = project.width, width > largestOutputSide { error("width", tooLarge) }
    if let height = project.height, height > largestOutputSide { error("height", tooLarge) }
    if let scale = project.scale {
        if project.width != nil || project.height != nil {
            error("scale", "give a scale, or a width and height, and not both")
        } else if !(scale > 0) {
            error("scale", "must be greater than zero")
        } else if Double(max(frame.width, frame.height)) * scale > Double(largestOutputSide) {
            error("scale", tooLarge)
        }
    }
    guard problems.isEmpty, let width = project.width, let height = project.height else { return problems }
    // The height the width asks for, and the width the height asks for; either may be the rounded one.
    let aspect = Double(frame.width) / Double(max(frame.height, 1))
    if abs(Double(width) / aspect - Double(height)) > 1, abs(Double(height) * aspect - Double(width)) > 1 {
        error("height", "\(width) by \(height) is not the shape of the frame, \(frame.width) by \(frame.height); give one of them")
    }
    return problems
}
