// ABOUTME: Tests for reading a project file into a project and writing a project as a file.
// ABOUTME: They cover every key, the problems a file can have with their key paths, and the round trip.

import MutoCore
import Testing

private func seconds(_ start: Double, _ end: Double) -> TimeRange {
    TimeRange(start: Time(seconds: start), end: Time(seconds: end))
}

/// The projects written and read again. Between them every field of a project has more than one value.
private let roundTripProjects = [
    Project(),
    Project(
        segments: [seconds(0, 4.1), seconds(6, 12.4)], speed: 0.25, crop: PixelRect(x: 4, y: 8, width: 640, height: 360),
        captions: [
            Caption(text: "two\nlines, \"quoted\"", range: seconds(1, 3.5)),
            Caption(text: "styled", range: seconds(6, 8), x: 0.2, y: 0.1, size: 0.05, color: "#000000")
        ],
        captionStyle: CaptionStyle(x: 0.4, y: 0.8, size: 0.1, color: "#FFE000"),
        fps: .fixed(12.5), loop: LoopMode.none, quality: 55, width: 320, height: 180,
        zoom: [
            ZoomRegion(range: seconds(1, 2), scale: 1.5),
            ZoomRegion(range: seconds(2, 4.5), scale: 3, centerX: 0.1, centerY: 0.9, ease: 0)
        ]
    ),
    Project(segments: [], fps: .source, loop: .palindrome, scale: 1.0 / 3)
]

/// Every value a project holds, each under the path of its field. The items of a list share one path.
private func fieldValues(of value: Any, at path: String = "project") -> [String: Set<String>] {
    let mirror = Mirror(reflecting: value)
    // An empty list holds no values; the fields of its items are counted where a list has some.
    if mirror.displayStyle == .collection, mirror.children.isEmpty { return [:] }
    guard mirror.displayStyle == .struct || mirror.displayStyle == .collection else {
        return [path: [String(reflecting: value)]]
    }
    var values: [String: Set<String>] = [:]
    for child in mirror.children {
        let childPath = mirror.displayStyle == .collection ? path + "[]" : path + "." + (child.label ?? "?")
        values.merge(fieldValues(of: child.value, at: childPath)) { $0.union($1) }
    }
    return values
}

@Suite("Project file")
struct ProjectFileTests {
    private func problems(of text: String) -> [Problem] {
        do {
            return try decodeProjectFile(text).warnings
        } catch {
            return error.problems
        }
    }

    @Test("a file with only its version is the default project, with no source")
    func empty() throws {
        let decoded = try decodeProjectFile("version = 1\n")
        #expect(decoded.file == ProjectFile(source: nil, project: Project()))
        #expect(decoded.warnings.isEmpty)
    }

    @Test("every key of the format is read")
    func everyKey() throws {
        let decoded = try decodeProjectFile("""
        version = 1
        source = "deploy-demo.mp4"          # relative to this file, or absolute

        [timeline]
        segments = [[0.0, 4.1], [6, 12.4]]
        speed = 2

        [frame]
        crop = { x = 0, y = 10, width = 1280, height = 800 }

        [caption_style]
        x = 0.4
        y = 0.8
        size = 0.1
        color = "#FFE000"

        [[captions]]
        start = 1.0
        end = 3.5
        text = "Deploying to production"

        [[captions]]
        start = 6
        end = 8.0
        text = "Done"
        x = 0.2
        y = 0.1
        size = 0.05
        color = "#000000"

        [export]
        format = "gif"
        width = 1280
        height = 800
        fps = 25
        loop = "palindrome"
        quality = 80
        """)
        let expected = Project(
            segments: [seconds(0, 4.1), seconds(6, 12.4)], speed: 2, crop: PixelRect(x: 0, y: 10, width: 1280, height: 800),
            captions: [
                Caption(text: "Deploying to production", range: seconds(1, 3.5)),
                Caption(text: "Done", range: seconds(6, 8), x: 0.2, y: 0.1, size: 0.05, color: "#000000")
            ],
            captionStyle: CaptionStyle(x: 0.4, y: 0.8, size: 0.1, color: "#FFE000"),
            fps: .fixed(25), loop: .palindrome, quality: 80, width: 1280, height: 800
        )
        #expect(decoded.file == ProjectFile(source: "deploy-demo.mp4", project: expected))
        #expect(decoded.warnings.isEmpty)
    }

    @Test("the frame rate may be the text source, and the size may be a scale")
    func sourceRateAndScale() throws {
        let project = try decodeProjectFile("version = 1\n[export]\nfps = \"source\"\nscale = 0.5\n").file.project
        #expect(project.fps == .source)
        #expect(project.scale == 0.5)
    }

    @Test("a file without a version, or with another version, is refused at the version")
    func version() {
        #expect(problems(of: "source = \"a.mp4\"") == [Problem(severity: .error, keyPath: "version", message: "is required, and must be 1")])
        #expect(problems(of: "version = 2") == [
            Problem(severity: .error, keyPath: "version", message: "version 2 is not one this muto reads; it reads version 1")
        ])
    }

    @Test("a key that is not in the format is an error at its key path, so that a slip of the hand is caught")
    func unknownKeys() {
        let found = problems(of: """
        version = 1
        sorce = "a.mp4"
        [export]
        qualty = 80
        [[captions]]
        text = "a"
        start = 0
        end = 1
        [[captions]]
        text = "b"
        start = 1
        end = 2
        colour = "#FFFFFF"
        """)
        #expect(found == ["sorce", "captions[1].colour", "export.qualty"].map {
            Problem(severity: .error, keyPath: $0, message: "is not a key of a project file")
        })
    }

    @Test("a value of the wrong kind is an error at its key path, and every problem is reported at once")
    func wrongKinds() {
        let found = problems(of: """
        version = 1
        source = 3
        [timeline]
        segments = [[0, 1], [2], "x"]
        speed = "fast"
        [frame]
        crop = { x = 0, y = 0, width = 10 }
        [[captions]]
        start = 0
        [export]
        width = 1.5
        fps = "fast"
        loop = "twice"
        format = "webp"
        """)
        #expect(found == [
            Problem(severity: .error, keyPath: "source", message: "must be text"),
            Problem(severity: .error, keyPath: "timeline.segments[1]", message: "must be [start, end] in seconds"),
            Problem(severity: .error, keyPath: "timeline.segments[2]", message: "must be [start, end] in seconds"),
            Problem(severity: .error, keyPath: "timeline.speed", message: "must be a number"),
            Problem(severity: .error, keyPath: "frame.crop.height", message: "is required"),
            Problem(severity: .error, keyPath: "captions[0].text", message: "is required"),
            Problem(severity: .error, keyPath: "captions[0].end", message: "is required"),
            Problem(severity: .error, keyPath: "export.format", message: "must be \"gif\""),
            Problem(severity: .error, keyPath: "export.width", message: "must be a whole number"),
            Problem(severity: .error, keyPath: "export.fps", message: "must be a number or \"source\""),
            Problem(severity: .error, keyPath: "export.loop", message: "must be \"none\", \"forever\" or \"palindrome\"")
        ])
    }

    @Test("text that is not TOML is refused with its line")
    func notTOML() {
        #expect(problems(of: "version = 1\nsource = ") == [Problem(severity: .error, keyPath: "line 2", message: "expected a value")])
    }

    @Test("zoom regions are read, each with its own center and ease or the defaults")
    func zoomRegions() throws {
        let project = try decodeProjectFile("""
        version = 1

        [[zoom]]
        start = 6.4
        end = 11.3
        scale = 1.4
        center = { x = 0.62, y = 0.35 }
        ease = 0.2

        [[zoom]]
        start = 12
        end = 12.4
        scale = 2
        """).file.project
        #expect(project.zoom == [
            ZoomRegion(range: seconds(6.4, 11.3), scale: 1.4, centerX: 0.62, centerY: 0.35, ease: 0.2),
            ZoomRegion(range: seconds(12, 12.4), scale: 2, centerX: 0.5, centerY: 0.5, ease: 0.4)
        ])
    }

    @Test("a zoom region needs its start, end and scale, and its center needs both x and y")
    func zoom() {
        #expect(problems(of: "version = 1\n[[zoom]]\nstart = 1\ncenter = { x = 0.5 }\nzoom = 2") == [
            Problem(severity: .error, keyPath: "zoom[0].end", message: "is required"),
            Problem(severity: .error, keyPath: "zoom[0].scale", message: "is required"),
            Problem(severity: .error, keyPath: "zoom[0].center.y", message: "is required"),
            Problem(severity: .error, keyPath: "zoom[0].zoom", message: "is not a key of a project file")
        ])
        #expect(problems(of: "version = 1\nzoom = 2") == [
            Problem(severity: .error, keyPath: "zoom", message: "must be given as [[zoom]] tables")
        ])
    }

    @Test("the encoder and its advanced options are read past with a warning")
    func encoderKeys() throws {
        let decoded = try decodeProjectFile("version = 1\n[export]\nencoder = \"muto\"\n[export.advanced]\nlossy = 20\nanything = true\n")
        #expect(decoded.file.project == Project())
        #expect(decoded.warnings == ["export.encoder", "export.advanced"].map {
            Problem(severity: .warning, keyPath: $0, message: "is not used by this version of muto")
        })
    }

    @Test("the default project is written with its settings spelled out")
    func writesDefaults() {
        #expect(encodeProjectFile(ProjectFile(source: "clip.mp4", project: Project())) == """
        version = 1
        source = "clip.mp4"

        [timeline]
        speed = 1.0

        [export]
        format = "gif"
        loop = "forever"
        quality = 90

        """)
    }

    @Test("a project written and read again is the same project", arguments: roundTripProjects)
    func roundTrip(project: Project) throws {
        let file = ProjectFile(source: "some folder/clip.mp4", project: project)
        let decoded = try decodeProjectFile(encodeProjectFile(file))
        #expect(decoded.file == file)
        #expect(decoded.warnings.isEmpty)
    }

    @Test("the projects written and read again give every field of a project more than one value, so no field is left out of the file unnoticed")
    func roundTripCoversEveryField() {
        var values: [String: Set<String>] = [:]
        for project in roundTripProjects {
            values.merge(fieldValues(of: project)) { $0.union($1) }
        }
        let unvaried = values.filter { $0.value.count < 2 }.keys.sorted()
        #expect(unvaried.isEmpty, "the round trip never changes \(unvaried); give one of its projects another value there")
    }
}

@Suite("Project file: numbers")
struct ProjectFileNumberTests {
    @Test("a number that is not finite is refused where it is", arguments: ["nan", "inf", "-inf"])
    func notFinite(value: String) {
        let failure = #expect(throws: ValidationFailure.self) { try decodeProjectFile("version = 1\n[timeline]\nspeed = \(value)\n") }
        #expect(failure?.problems == [Problem(severity: .error, keyPath: "timeline.speed", message: "must be a finite number")])
    }
}
