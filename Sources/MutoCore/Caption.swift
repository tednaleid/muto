// ABOUTME: Captions: text drawn over the output for a range of source time, and the style captions share.
// ABOUTME: Positions and sizes are fractions of the output frame, so a caption keeps its place at any output size.

import Foundation

public struct CaptionColor: Hashable, Codable, Sendable {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public static let white = CaptionColor(red: 255, green: 255, blue: 255)
    public static let black = CaptionColor(red: 0, green: 0, blue: 0)

    /// How bright the colour looks, from 0 for black to 1 for white: the relative luminance of sRGB.
    var luminance: Double {
        func linear(_ channel: UInt8) -> Double {
            let value = Double(channel) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// The colour of the outline around letters of this colour: black or white, whichever has the higher contrast ratio with it.
    public var outline: CaptionColor {
        let againstWhite = 1.05 / (luminance + 0.05)
        let againstBlack = (luminance + 0.05) / 0.05
        return againstBlack >= againstWhite ? .black : .white
    }

    /// Reads `#RRGGBB`. Anything else is nil.
    public init?(hex: String) {
        let digits = hex.dropFirst()
        guard hex.first == "#", digits.count == 6, digits.allSatisfy(\.isHexDigit), let value = UInt32(digits, radix: 16) else { return nil }
        self.init(red: UInt8(value >> 16), green: UInt8((value >> 8) & 0xFF), blue: UInt8(value & 0xFF))
    }
}

/// Where and how a caption is drawn unless it sets its own.
public struct CaptionStyle: Equatable, Codable, Sendable {
    /// The centre of the text, as fractions of the output frame from its top left.
    public var x: Double
    public var y: Double
    /// The height of the text as a fraction of the output's height.
    public var size: Double
    /// Written `#RRGGBB`.
    public var color: String

    public init(x: Double = 0.5, y: Double = 0.9, size: Double = 0.08, color: String = "#FFFFFF") {
        self.x = x
        self.y = y
        self.size = size
        self.color = color
    }
}

public struct Caption: Equatable, Codable, Sendable {
    public var text: String
    /// The source time during which the caption is shown.
    public var range: TimeRange
    /// Each of these, when given, replaces the project's caption style for this caption.
    public var x: Double?
    public var y: Double?
    public var size: Double?
    public var color: String?

    public init(text: String, range: TimeRange, x: Double? = nil, y: Double? = nil, size: Double? = nil, color: String? = nil) {
        self.text = text
        self.range = range
        self.x = x
        self.y = y
        self.size = size
        self.color = color
    }
}

/// A caption with its style worked out, as a renderer draws it.
public struct PlannedCaption: Equatable, Codable, Sendable {
    public var text: String
    public var range: TimeRange
    public var x: Double
    public var y: Double
    public var size: Double
    public var color: CaptionColor

    public init(text: String, range: TimeRange, x: Double, y: Double, size: Double, color: CaptionColor) {
        self.text = text
        self.range = range
        self.x = x
        self.y = y
        self.size = size
        self.color = color
    }
}

/// The sizes a caption may have, as fractions of the output's height.
public let captionSizeRange = 0.02...0.5

/// Each of the project's captions with the project's style, except where the caption sets its own.
public func plannedCaptions(of project: Project) -> [PlannedCaption] {
    let style = project.captionStyle
    return project.captions.map { caption in
        PlannedCaption(
            text: caption.text, range: caption.range, x: caption.x ?? style.x, y: caption.y ?? style.y, size: caption.size ?? style.size,
            color: CaptionColor(hex: caption.color ?? style.color) ?? .white
        )
    }
}

func captionProblems(of project: Project, source: SourceInfo) -> [Problem] {
    let style = project.captionStyle
    var problems = styleProblems(x: style.x, y: style.y, size: style.size, color: style.color, keyPath: "caption_style")
    for (index, caption) in project.captions.enumerated() {
        let keyPath = "captions[\(index)]"
        if caption.text.allSatisfy(\.isWhitespace) {
            problems.append(Problem(severity: .warning, keyPath: keyPath + ".text", message: "is empty, so nothing is drawn"))
        }
        if caption.range.isEmpty {
            problems.append(Problem(severity: .error, keyPath: keyPath, message: "the end must be after the start"))
        } else if caption.range.start >= source.duration || caption.range.end <= .zero {
            problems.append(Problem(severity: .warning, keyPath: keyPath, message: "lies outside the source and is never shown"))
        }
        problems += styleProblems(x: caption.x, y: caption.y, size: caption.size, color: caption.color, keyPath: keyPath)
    }
    return problems
}

private func styleProblems(x: Double?, y: Double?, size: Double?, color: String?, keyPath: String) -> [Problem] {
    var problems: [Problem] = []
    for (name, value) in [("x", x), ("y", y)] {
        if let value, !(0...1).contains(value) {
            problems.append(Problem(severity: .error, keyPath: "\(keyPath).\(name)", message: "must be from 0 to 1"))
        }
    }
    if let size, !captionSizeRange.contains(size) {
        problems.append(Problem(
            severity: .error, keyPath: keyPath + ".size",
            message: "must be from \(describe(captionSizeRange.lowerBound)) to \(describe(captionSizeRange.upperBound))"
        ))
    }
    if let color, CaptionColor(hex: color) == nil {
        problems.append(Problem(severity: .error, keyPath: keyPath + ".color", message: "must be a colour written as #RRGGBB"))
    }
    return problems
}
