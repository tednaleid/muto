// ABOUTME: Tests for the TOML reader and writer that the project file is built on.
// ABOUTME: They cover the parts of TOML a project file uses, and that what is left out is refused in words.

import MutoCore
import Testing

@Suite("TOML")
struct TOMLTests {
    @Test("keys with a value of each kind")
    func scalars() throws {
        let table = try parseTOML("""
        name = "muto"
        count = 3
        big = 1_000
        ratio = 0.5
        tiny = 1e-3
        negative = -2
        on = true
        off = false
        """)
        #expect(table["name"] == .string("muto"))
        #expect(table["count"] == .integer(3))
        #expect(table["big"] == .integer(1000))
        #expect(table["ratio"] == .float(0.5))
        #expect(table["tiny"] == .float(0.001))
        #expect(table["negative"] == .integer(-2))
        #expect(table["on"] == .boolean(true))
        #expect(table["off"] == .boolean(false))
        #expect(table.keys == ["name", "count", "big", "ratio", "tiny", "negative", "on", "off"])
    }

    @Test("comments and blank lines are skipped")
    func comments() throws {
        let table = try parseTOML("# a file\n\nspeed = 2 # twice\n")
        #expect(table["speed"] == .integer(2))
        #expect(table.keys == ["speed"])
    }

    @Test("strings: escapes, literal strings, and strings of several lines")
    func strings() throws {
        let table = try parseTOML(#"""
        escaped = "one\ntwo \"quoted\" \\ \u00e9"
        literal = 'C:\path "as is"'
        hash = "#FFE000"
        lines = """
        first
        second"""
        raw = '''
        a\b'''
        """#)
        #expect(table["escaped"] == .string("one\ntwo \"quoted\" \\ \u{e9}"))
        #expect(table["literal"] == .string(#"C:\path "as is""#))
        #expect(table["hash"] == .string("#FFE000"))
        #expect(table["lines"] == .string("first\nsecond"))
        #expect(table["raw"] == .string(#"a\b"#))
    }

    @Test("arrays may nest, run over several lines, and end with a comma")
    func arrays() throws {
        let table = try parseTOML("""
        segments = [[0.0, 4.1], [6, 12.4]]
        words = [
          "a", # the first
          "b",
        ]
        empty = []
        """)
        #expect(table["segments"] == .array([.array([.float(0), .float(4.1)]), .array([.integer(6), .float(12.4)])]))
        #expect(table["words"] == .array([.string("a"), .string("b")]))
        #expect(table["empty"] == .array([]))
    }

    @Test("tables: headers, dotted headers, inline tables and dotted keys")
    func tables() throws {
        let table = try parseTOML("""
        top = 1

        [frame]
        crop = { x = 0, y = 2, width = 1280, height = 800 }

        [export.advanced]
        lossy = 20

        [export]
        size.width = 640
        """)
        #expect(table["top"] == .integer(1))
        #expect(table["frame"]?.table?["crop"]?.table?["width"] == .integer(1280))
        #expect(table["frame"]?.table?["crop"]?.table?.keys == ["x", "y", "width", "height"])
        #expect(table["export"]?.table?["advanced"]?.table?["lossy"] == .integer(20))
        #expect(table["export"]?.table?["size"]?.table?["width"] == .integer(640))
    }

    @Test("an array of tables gains a table at each header")
    func arraysOfTables() throws {
        let table = try parseTOML("""
        [[captions]]
        text = "one"

        [[captions]]
        text = "two"
        y = 0.1
        """)
        guard case .array(let captions)? = table["captions"] else {
            Issue.record("captions is not an array")
            return
        }
        #expect(captions.count == 2)
        #expect(captions[0].table?["text"] == .string("one"))
        #expect(captions[1].table?["y"] == .float(0.1))
    }

    @Test("what cannot be read is refused with its line", arguments: [
        ("a = 1\na = 2", 2),
        ("a = \"open", 1),
        ("a = ", 1),
        ("a 1", 1),
        ("[frame]\n[frame]", 2),
        ("when = 1979-05-27", 1),
        ("a = 1 b = 2", 1),
        ("ok = 1\n\nlist = [1, 2", 3),
        ("a = { b = 1", 1),
        ("a = tru", 1)
    ])
    func refused(text: String, line: Int) {
        let error = #expect(throws: TOMLError.self) { try parseTOML(text) }
        #expect(error?.line == line)
    }

    @Test("a date is refused in words that say dates are left out")
    func dates() {
        let error = #expect(throws: TOMLError.self) { try parseTOML("when = 1979-05-27") }
        #expect(error?.message.contains("date") == true)
    }

    @Test("written text reads back as the same table, with top-level tables under headers")
    func roundTrip() throws {
        var crop = TOMLTable()
        crop["x"] = .integer(0)
        crop["width"] = .integer(1280)
        var frame = TOMLTable()
        frame["crop"] = .table(crop)
        var caption = TOMLTable()
        caption["text"] = .string("line one\nline \"two\"")
        caption["start"] = .float(1)
        var table = TOMLTable()
        table["version"] = .integer(1)
        table["frame"] = .table(frame)
        table["source"] = .string("deploy demo.mp4")
        table["segments"] = .array([.array([.float(0), .float(4.1)])])
        table["captions"] = .array([.table(caption), .table(caption)])
        let text = tomlText(of: table)
        #expect(try parseTOML(text) == table)
        #expect(text.hasPrefix("version = 1\nsource = \"deploy demo.mp4\"\nsegments = [[0.0, 4.1]]\n"))
        #expect(text.contains("\n[frame]\ncrop = { x = 0, width = 1280 }\n"))
        #expect(text.contains("\n[[captions]]\ntext = \"line one\\nline \\\"two\\\"\"\nstart = 1.0\n"))
    }
}
