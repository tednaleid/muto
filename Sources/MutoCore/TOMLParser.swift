// ABOUTME: Reads TOML text into a table of values.
// ABOUTME: It reads strings, numbers, booleans, arrays, tables and arrays of tables, and refuses dates and times in words.

/// The text as a table, or the first thing in it that cannot be read, with its line.
public func parseTOML(_ text: String) throws(TOMLError) -> TOMLTable {
    var parser = TOMLParser(text)
    return try parser.document()
}

private struct TOMLParser {
    private let scalars: [Unicode.Scalar]
    private var index = 0
    private var line = 1
    private var root = TOMLTable()
    /// The table that the keys being read belong to.
    private var header: [String] = []
    /// The tables that a header has named, so that naming one again is refused.
    private var named: Set<[String]> = []
    /// The arrays that `[[headers]]` made, which alone may gain a table at another such header.
    private var tableArrays: Set<[String]> = []

    init(_ text: String) {
        scalars = Array(text.unicodeScalars)
    }

    private var current: Unicode.Scalar? { index < scalars.count ? scalars[index] : nil }

    private func error(_ message: String) -> TOMLError {
        TOMLError(line: line, message: message)
    }

    private func isAhead(_ text: String) -> Bool {
        let wanted = Array(text.unicodeScalars)
        return index + wanted.count <= scalars.count && Array(scalars[index..<index + wanted.count]) == wanted
    }

    // MARK: Lines

    mutating func document() throws(TOMLError) -> TOMLTable {
        while true {
            skipBlank(acrossLines: true)
            guard let scalar = current else { return root }
            if scalar == "[" {
                try readHeader()
            } else {
                let keys = try readKeys()
                skipBlank(acrossLines: false)
                guard current == "=" else { throw error("expected = after the key \(keys.joined(separator: "."))") }
                index += 1
                skipBlank(acrossLines: false)
                let value = try readValue()
                root = try inserting(value, at: (header + keys)[...], into: root)
            }
            try endLine()
        }
    }

    /// Skips spaces and tabs, and with `acrossLines` also line ends and comments.
    private mutating func skipBlank(acrossLines: Bool) {
        while let scalar = current {
            if scalar == " " || scalar == "\t" || (acrossLines && scalar == "\r") {
                index += 1
            } else if acrossLines, scalar == "\n" {
                index += 1
                line += 1
            } else if acrossLines, scalar == "#" {
                skipComment()
            } else {
                return
            }
        }
    }

    private mutating func skipComment() {
        while let scalar = current, scalar != "\n" { index += 1 }
    }

    /// After a key and its value, or a header, only a comment may follow on the line.
    private mutating func endLine() throws(TOMLError) {
        skipBlank(acrossLines: false)
        if current == "#" { skipComment() }
        if current == "\r" { index += 1 }
        guard let scalar = current else { return }
        guard scalar == "\n" else { throw error("expected the end of the line") }
    }

    private mutating func readHeader() throws(TOMLError) {
        let isArray = isAhead("[[")
        index += isArray ? 2 : 1
        skipBlank(acrossLines: false)
        let keys = try readKeys()
        skipBlank(acrossLines: false)
        guard isAhead(isArray ? "]]" : "]") else { throw error("expected \(isArray ? "]]" : "]") to end the header") }
        index += isArray ? 2 : 1
        if isArray {
            guard !named.contains(keys) else { throw error("\(keys.joined(separator: ".")) is already a table") }
            root = try addingTable(toArrayAt: keys[...], into: root, path: [])
            tableArrays.insert(keys)
            // The tables named inside the last table of the array belong to it, and the next one starts without them.
            named = named.filter { Array($0.prefix(keys.count)) != keys }
        } else {
            guard named.insert(keys).inserted, !tableArrays.contains(keys) else {
                throw error("the table \(keys.joined(separator: ".")) is given twice")
            }
            root = try inserting(nil, at: keys[...], into: root)
        }
        header = keys
    }
}

// MARK: Building

extension TOMLParser {
    /// `table` with `value` at `path`, making the tables on the way. Nil makes sure a table is at `path`.
    /// A step through an array of tables goes into its last table.
    private func inserting(_ value: TOMLValue?, at path: ArraySlice<String>, into table: TOMLTable) throws(TOMLError) -> TOMLTable {
        guard let key = path.first else { return table }
        var table = table
        if path.count == 1 {
            try put(value, at: key, in: &table)
            return table
        }
        switch table[key] {
        case nil:
            table[key] = .table(try inserting(value, at: path.dropFirst(), into: TOMLTable()))
        case .table(let inner):
            table[key] = .table(try inserting(value, at: path.dropFirst(), into: inner))
        case .array(var items):
            guard let last = items.last?.table else { throw error("\(key) is not a table") }
            items[items.count - 1] = .table(try inserting(value, at: path.dropFirst(), into: last))
            table[key] = .array(items)
        default:
            throw error("\(key) is not a table")
        }
        return table
    }

    private func put(_ value: TOMLValue?, at key: String, in table: inout TOMLTable) throws(TOMLError) {
        if let value {
            guard table[key] == nil else { throw error("the key \(key) is given twice") }
            table[key] = value
        } else if table[key] == nil {
            table[key] = .table(TOMLTable())
        } else if table[key]?.table == nil {
            throw error("\(key) is not a table")
        }
    }

    private func addingTable(toArrayAt path: ArraySlice<String>, into table: TOMLTable, path done: [String]) throws(TOMLError) -> TOMLTable {
        guard let key = path.first else { return table }
        var table = table
        if path.count == 1 {
            switch table[key] {
            case nil:
                table[key] = .array([.table(TOMLTable())])
            case .array(let items) where tableArrays.contains(done + [key]):
                table[key] = .array(items + [.table(TOMLTable())])
            default:
                throw error("\(key) is not an array of tables")
            }
            return table
        }
        switch table[key] {
        case nil:
            table[key] = .table(try addingTable(toArrayAt: path.dropFirst(), into: TOMLTable(), path: done + [key]))
        case .table(let inner):
            table[key] = .table(try addingTable(toArrayAt: path.dropFirst(), into: inner, path: done + [key]))
        case .array(var items):
            guard let last = items.last?.table else { throw error("\(key) is not a table") }
            items[items.count - 1] = .table(try addingTable(toArrayAt: path.dropFirst(), into: last, path: done + [key]))
            table[key] = .array(items)
        default:
            throw error("\(key) is not a table")
        }
        return table
    }
}

// MARK: Keys and values

extension TOMLParser {
    /// One key, or several joined by dots.
    private mutating func readKeys() throws(TOMLError) -> [String] {
        var keys: [String] = []
        while true {
            keys.append(try readKey())
            skipBlank(acrossLines: false)
            guard current == "." else { return keys }
            index += 1
            skipBlank(acrossLines: false)
        }
    }

    private mutating func readKey() throws(TOMLError) -> String {
        if current == "\"" { return try readBasicString() }
        if current == "'" { return try readLiteralString() }
        var key = String.UnicodeScalarView()
        while let scalar = current, isBareKeyScalar(scalar) {
            key.append(scalar)
            index += 1
        }
        guard !key.isEmpty else { throw error("expected a key") }
        return String(key)
    }

    private mutating func readValue() throws(TOMLError) -> TOMLValue {
        switch current {
        case nil, "\n", "\r", "#":
            throw error("expected a value")
        case "\"":
            return .string(isAhead("\"\"\"") ? try readLongString(quote: "\"") : try readBasicString())
        case "'":
            return .string(isAhead("'''") ? try readLongString(quote: "'") : try readLiteralString())
        case "[":
            return try readArray()
        case "{":
            return try readInlineTable()
        default:
            return try readWord()
        }
    }

    private mutating func readArray() throws(TOMLError) -> TOMLValue {
        let start = line
        index += 1
        var items: [TOMLValue] = []
        while true {
            skipBlank(acrossLines: true)
            if current == "]" {
                index += 1
                return .array(items)
            }
            guard current != nil else { throw TOMLError(line: start, message: "the array that starts here has no ]") }
            items.append(try readValue())
            skipBlank(acrossLines: true)
            if current == "," {
                index += 1
            } else if current != "]" {
                guard current != nil else { throw TOMLError(line: start, message: "the array that starts here has no ]") }
                throw error("expected , or ] in the array")
            }
        }
    }

    private mutating func readInlineTable() throws(TOMLError) -> TOMLValue {
        index += 1
        var table = TOMLTable()
        skipBlank(acrossLines: false)
        if current == "}" {
            index += 1
            return .table(table)
        }
        while true {
            skipBlank(acrossLines: false)
            let keys = try readKeys()
            skipBlank(acrossLines: false)
            guard current == "=" else { throw error("expected = after the key \(keys.joined(separator: "."))") }
            index += 1
            skipBlank(acrossLines: false)
            table = try inserting(try readValue(), at: keys[...], into: table)
            skipBlank(acrossLines: false)
            if current == "," {
                index += 1
            } else if current == "}" {
                index += 1
                return .table(table)
            } else {
                throw error("expected , or } in the table")
            }
        }
    }

    private static let words: [String: TOMLValue] = [
        "true": .boolean(true), "false": .boolean(false), "inf": .float(.infinity), "+inf": .float(.infinity),
        "-inf": .float(-.infinity), "nan": .float(.nan), "+nan": .float(.nan), "-nan": .float(.nan)
    ]

    private static func number(_ digits: String) -> TOMLValue? {
        for (prefix, radix) in [("0x", 16), ("0o", 8), ("0b", 2)] where digits.hasPrefix(prefix) {
            return Int(digits.dropFirst(2), radix: radix).map(TOMLValue.integer)
        }
        guard !digits.isEmpty, digits.unicodeScalars.allSatisfy({ "0123456789+-.eE".unicodeScalars.contains($0) }) else { return nil }
        if let whole = Int(digits) { return .integer(whole) }
        guard digits.unicodeScalars.contains(where: { ".eE".unicodeScalars.contains($0) }) else { return nil }
        return Double(digits).map(TOMLValue.float)
    }

    /// A number or a boolean: the text up to the next space, comma, bracket, comment or line end.
    private mutating func readWord() throws(TOMLError) -> TOMLValue {
        var word = ""
        while let scalar = current, !" \t\r\n,]}#".unicodeScalars.contains(scalar) {
            word.unicodeScalars.append(scalar)
            index += 1
        }
        if let named = Self.words[word] { return named }
        if let number = Self.number(word.replacing("_", with: "")) { return number }
        if word.first?.isNumber == true, word.contains("-") || word.contains(":") {
            throw error("\(word) looks like a date or a time, which this reader leaves out; write it as text in quotes")
        }
        throw error("\(word) is not a value; text needs quotes")
    }
}

// MARK: Strings

extension TOMLParser {
    private mutating func readBasicString() throws(TOMLError) -> String {
        index += 1
        var text = String.UnicodeScalarView()
        while let scalar = current {
            index += 1
            switch scalar {
            case "\"": return String(text)
            case "\n": throw error("the text has no closing quote")
            case "\\": text.append(try readEscape())
            default: text.append(scalar)
            }
        }
        throw error("the text has no closing quote")
    }

    private mutating func readLiteralString() throws(TOMLError) -> String {
        index += 1
        var text = String.UnicodeScalarView()
        while let scalar = current {
            index += 1
            if scalar == "'" { return String(text) }
            if scalar == "\n" { break }
            text.append(scalar)
        }
        throw error("the text has no closing quote")
    }

    /// Text between three quotes, which may run over several lines. A line end straight after the opening quotes is not part of it.
    /// Between double quotes, escapes are read, and a backslash at the end of a line joins the next line to it.
    private mutating func readLongString(quote: Unicode.Scalar) throws(TOMLError) -> String {
        let start = line
        let fence = String(String.UnicodeScalarView(repeating: quote, count: 3))
        index += 3
        if current == "\r" { index += 1 }
        if current == "\n" {
            index += 1
            line += 1
        }
        var text = String.UnicodeScalarView()
        while let scalar = current {
            if isAhead(fence) {
                index += 3
                return String(text)
            }
            index += 1
            if scalar == "\n" { line += 1 }
            if scalar == "\\", quote == "\"" {
                if current == "\n" || current == "\r" || current == " " || current == "\t" {
                    skipBlank(acrossLines: true)
                } else {
                    text.append(try readEscape())
                }
            } else if scalar != "\r" {
                text.append(scalar)
            }
        }
        throw TOMLError(line: start, message: "the text that starts here has no closing quotes")
    }

    /// The character an escape stands for. The backslash has been read.
    private mutating func readEscape() throws(TOMLError) -> Unicode.Scalar {
        guard let scalar = current else { throw error("the text has no closing quote") }
        index += 1
        if let escaped = Self.escapes[scalar] { return escaped }
        guard scalar == "u" || scalar == "U" else { throw error("\\\(scalar) is not an escape") }
        let count = scalar == "u" ? 4 : 8
        guard index + count <= scalars.count else { throw error("\\\(scalar) needs \(count) hexadecimal digits") }
        let digits = String(String.UnicodeScalarView(scalars[index..<index + count]))
        guard let value = UInt32(digits, radix: 16), let escaped = Unicode.Scalar(value) else {
            throw error("\\\(scalar)\(digits) is not a character")
        }
        index += count
        return escaped
    }

    private static let escapes: [Unicode.Scalar: Unicode.Scalar] = [
        "b": "\u{8}", "t": "\t", "n": "\n", "f": "\u{C}", "r": "\r", "\"": "\"", "\\": "\\"
    ]
}
