// ABOUTME: TOML values, and writing a table of them as text. The project file is built on these.
// ABOUTME: Dates and times are left out, since a project has none.

public enum TOMLValue: Equatable, Sendable {
    case string(String)
    case integer(Int)
    case float(Double)
    case boolean(Bool)
    case array([TOMLValue])
    case table(TOMLTable)

    public var table: TOMLTable? {
        if case .table(let table) = self { table } else { nil }
    }
}

/// Keys and their values. The keys keep the order they were added in, which is the order they are written in;
/// two tables are equal when they hold the same values, in whatever order.
public struct TOMLTable: Sendable {
    public private(set) var keys: [String] = []
    private var values: [String: TOMLValue] = [:]

    public init() {}

    public subscript(key: String) -> TOMLValue? {
        get { values[key] }
        set {
            if newValue == nil {
                keys.removeAll { $0 == key }
            } else if values[key] == nil {
                keys.append(key)
            }
            values[key] = newValue
        }
    }
}

extension TOMLTable: Equatable {
    public static func == (lhs: TOMLTable, rhs: TOMLTable) -> Bool {
        lhs.values == rhs.values
    }
}

public struct TOMLError: Error, Equatable, CustomStringConvertible {
    public var line: Int
    public var message: String

    public var description: String { "line \(line): \(message)" }
}

/// The table as TOML text. Its plain values come first, then each table it holds under a `[header]` and each array of
/// tables under `[[headers]]`. Tables further in are written inline.
public func tomlText(of table: TOMLTable) -> String {
    var lines: [String] = []
    var sections: [String] = []
    for key in table.keys {
        guard let value = table[key] else { continue }
        switch value {
        case .table(let inner):
            sections.append(section("[\(written(key: key))]", inner))
        case .array(let items) where !items.isEmpty && items.allSatisfy({ $0.table != nil }):
            sections += items.compactMap(\.table).map { section("[[\(written(key: key))]]", $0) }
        default:
            lines.append(entry(key, value))
        }
    }
    return ([lines.joined(separator: "\n")] + sections).filter { !$0.isEmpty }.joined(separator: "\n\n") + "\n"
}

private func section(_ header: String, _ table: TOMLTable) -> String {
    ([header] + table.keys.compactMap { key in table[key].map { entry(key, $0) } }).joined(separator: "\n")
}

private func entry(_ key: String, _ value: TOMLValue) -> String {
    "\(written(key: key)) = \(written(value))"
}

private func written(key: String) -> String {
    let isBare = !key.isEmpty && key.unicodeScalars.allSatisfy(isBareKeyScalar)
    return isBare ? key : written(string: key)
}

func isBareKeyScalar(_ scalar: Unicode.Scalar) -> Bool {
    switch scalar {
    case "a"..."z", "A"..."Z", "0"..."9", "_", "-": true
    default: false
    }
}

private func written(_ value: TOMLValue) -> String {
    switch value {
    case .string(let text): written(string: text)
    case .integer(let number): String(number)
    case .float(let number): number.isNaN ? "nan" : number.isInfinite ? (number < 0 ? "-inf" : "inf") : "\(number)"
    case .boolean(let flag): flag ? "true" : "false"
    case .array(let items): "[" + items.map(written).joined(separator: ", ") + "]"
    case .table(let table):
        table.keys.isEmpty ? "{}" : "{ " + table.keys.compactMap { key in table[key].map { entry(key, $0) } }.joined(separator: ", ") + " }"
    }
}

private func written(string: String) -> String {
    var text = "\""
    for scalar in string.unicodeScalars {
        switch scalar {
        case "\"": text += "\\\""
        case "\\": text += "\\\\"
        case "\n": text += "\\n"
        case "\r": text += "\\r"
        case "\t": text += "\\t"
        default:
            if scalar.value < 0x20 || scalar.value == 0x7F {
                let digits = String(scalar.value, radix: 16, uppercase: true)
                text += "\\u" + String(repeating: "0", count: 4 - digits.count) + digits
            } else {
                text.unicodeScalars.append(scalar)
            }
        }
    }
    return text + "\""
}
