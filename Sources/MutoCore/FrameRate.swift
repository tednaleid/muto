// ABOUTME: The output frame rate of a project: a fixed number of frames per second, or the source's own frames.
// ABOUTME: Written as a number or as the text "source".

public enum FrameRate: Equatable, Sendable {
    case fixed(Double)
    /// Keeps each source frame and its delay. Only for a source that lists its frame delays, which a GIF does.
    case source
}

extension FrameRate: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    public init(floatLiteral value: Double) {
        self = .fixed(value)
    }

    public init(integerLiteral value: Int) {
        self = .fixed(Double(value))
    }
}

extension FrameRate: Codable {
    private static let sourceText = "source"

    public init(from decoder: any Swift.Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let fps = try? container.decode(Double.self) {
            self = .fixed(fps)
        } else if try container.decode(String.self) == Self.sourceText {
            self = .source
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "a frame rate is a number or \"source\"")
        }
    }

    public func encode(to encoder: any Swift.Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .fixed(let fps): try container.encode(fps)
        case .source: try container.encode(Self.sourceText)
        }
    }
}
