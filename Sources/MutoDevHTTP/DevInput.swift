// ABOUTME: Keyboard and pointer input the dev server can send to the app's window, and how it is written as text.
// ABOUTME: Points are measured from the top left of the window's content, in points.

#if DEBUG
import Foundation

public enum DevModifier: String, Sendable {
    case cmd
    case shift
    case option
    case control
}

/// A key on a US keyboard, by its virtual key code.
public struct DevKey: Equatable, Sendable {
    public var code: UInt16
    public var modifiers: Set<DevModifier>

    public init(code: UInt16, modifiers: Set<DevModifier> = []) {
        self.code = code
        self.modifiers = modifiers
    }

    private static let named: [String: UInt16] = [
        "return": 36, "tab": 48, "space": 49, "delete": 51, "escape": 53, "left": 123, "right": 124, "down": 125, "up": 126
    ]

    private static let codes: [Character: UInt16] = [
        "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13,
        "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "9": 25, "7": 26,
        "-": 27, "8": 28, "0": 29, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, ",": 43, "n": 45,
        "m": 46, ".": 47, " ": 49
    ]

    /// The key that types `character`, when a US keyboard has one that needs no modifier.
    public init?(typing character: Character) {
        guard let code = Self.codes[character] else { return nil }
        self.init(code: code)
    }

    /// A key written as its name or character, after any modifiers: `cmd+shift+z`, `delete`, `i`.
    public init?(_ text: String) {
        var parts = text.split(separator: "+", omittingEmptySubsequences: false).map(String.init)
        guard let name = parts.popLast() else { return nil }
        guard let modifiers = Set<DevModifier>(names: parts) else { return nil }
        guard let code = Self.named[name] ?? (name.count == 1 ? name.first.flatMap { Self.codes[$0] } : nil) else { return nil }
        self.init(code: code, modifiers: modifiers)
    }
}

extension Set<DevModifier> {
    /// Nil when a name is not a modifier.
    init?(names: [String]) {
        self.init()
        for name in names {
            guard let modifier = DevModifier(rawValue: name) else { return nil }
            insert(modifier)
        }
    }
}

public struct DevPoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public enum DevInput: Equatable, Sendable {
    case key(DevKey)
    case click(DevPoint, count: Int, modifiers: Set<DevModifier>)
    /// The pointer stays down at `to` for `holdSeconds` before it is released.
    case drag(from: DevPoint, to: DevPoint, holdSeconds: Double, modifiers: Set<DevModifier>)

    /// A click written as `x y [count] [modifiers]`.
    public init?(click text: String) {
        guard let pointer = Pointer(text, points: 1), let count = Int(exactly: pointer.extra ?? 1), count >= 1 else { return nil }
        self = .click(pointer.points[0], count: count, modifiers: pointer.modifiers)
    }

    /// A drag written as `x1 y1 x2 y2 [hold seconds] [modifiers]`.
    public init?(drag text: String) {
        guard let pointer = Pointer(text, points: 2), pointer.extra ?? 0 >= 0 else { return nil }
        self = .drag(from: pointer.points[0], to: pointer.points[1], holdSeconds: pointer.extra ?? 0, modifiers: pointer.modifiers)
    }
}

/// The parts of a click or drag: its points, then one more number if given, then modifiers if given.
private struct Pointer {
    var points: [DevPoint] = []
    var extra: Double?
    var modifiers: Set<DevModifier> = []

    init?(_ text: String, points count: Int) {
        var words = text.split(whereSeparator: \.isWhitespace).map(String.init)
        if let last = words.last, Double(last) == nil {
            guard let modifiers = Set<DevModifier>(names: last.split(separator: "+").map(String.init)) else { return nil }
            self.modifiers = modifiers
            words.removeLast()
        }
        let numbers = words.compactMap(Double.init)
        guard numbers.count == words.count, numbers.count == 2 * count || numbers.count == 2 * count + 1 else { return nil }
        points = (0..<count).map { DevPoint(x: numbers[2 * $0], y: numbers[2 * $0 + 1]) }
        extra = numbers.count > 2 * count ? numbers[2 * count] : nil
    }
}
#endif
