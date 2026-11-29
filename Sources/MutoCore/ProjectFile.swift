// ABOUTME: The project file: a project and the path of its source, read from and written as TOML.
// ABOUTME: Reading reports every problem at once with its key path; see docs/PROJECT_FORMAT.md.

public struct ProjectFile: Equatable, Sendable {
    /// The path of the source as written in the file: absolute, or relative to the file.
    public var source: String?
    public var project: Project

    public init(source: String? = nil, project: Project) {
        self.source = source
        self.project = project
    }
}

/// The version of the format that is read and written.
public let projectFileVersion = 1

/// The project a file's text describes, with the warnings about it. Whether the project suits its source is
/// for `validate`, which needs the source.
public func decodeProjectFile(_ text: String) throws(ValidationFailure) -> (file: ProjectFile, warnings: [Problem]) {
    let root: TOMLTable
    do {
        root = try parseTOML(text)
    } catch {
        throw ValidationFailure(problems: [Problem(severity: .error, keyPath: "line \(error.line)", message: error.message)])
    }
    var reader = ProjectFileReader()
    let file = reader.file(root)
    guard !reader.problems.contains(where: { $0.severity == .error }) else { throw ValidationFailure(problems: reader.problems) }
    return (file, reader.problems)
}

/// The keys of one table as they are read, so that the ones left over can be reported.
private struct Keys {
    let table: TOMLTable
    /// The key path of the table, with a dot after it, or nothing for the file itself.
    let prefix: String
    var read: Set<String> = []

    init(_ table: TOMLTable, at path: String) {
        self.table = table
        prefix = path.isEmpty ? "" : path + "."
    }

    mutating func value(_ key: String) -> TOMLValue? {
        read.insert(key)
        return table[key]
    }

    func path(_ key: String) -> String { prefix + key }
}

private struct ProjectFileReader {
    var problems: [Problem] = []

    private mutating func error(_ keyPath: String, _ message: String) {
        problems.append(Problem(severity: .error, keyPath: keyPath, message: message))
    }

    private mutating func reportUnread(_ keys: Keys) {
        for key in keys.table.keys where !keys.read.contains(key) {
            error(keys.path(key), "is not a key of a project file")
        }
    }

    // MARK: Values

    private mutating func number(_ keys: inout Keys, _ key: String) -> Double? {
        switch keys.value(key) {
        case nil: return nil
        case .float(let number) where number.isFinite: return number
        case .float:
            error(keys.path(key), "must be a finite number")
            return nil
        case .integer(let number): return Double(number)
        default:
            error(keys.path(key), "must be a number")
            return nil
        }
    }

    private mutating func whole(_ keys: inout Keys, _ key: String) -> Int? {
        switch keys.value(key) {
        case nil: return nil
        case .integer(let number): return number
        default:
            error(keys.path(key), "must be a whole number")
            return nil
        }
    }

    private mutating func text(_ keys: inout Keys, _ key: String) -> String? {
        switch keys.value(key) {
        case nil: return nil
        case .string(let text): return text
        default:
            error(keys.path(key), "must be text")
            return nil
        }
    }

    private mutating func table(_ keys: inout Keys, _ key: String) -> Keys? {
        switch keys.value(key) {
        case nil: return nil
        case .table(let table): return Keys(table, at: keys.path(key))
        default:
            error(keys.path(key), "must be a table")
            return nil
        }
    }

    /// A value that must be given. Its absence is reported; a value of the wrong kind has been reported by `read`.
    private mutating func required<Value>(_ keys: inout Keys, _ key: String, _ read: (inout Self, inout Keys, String) -> Value?) -> Value? {
        guard keys.table[key] != nil else {
            _ = keys.value(key)
            error(keys.path(key), "is required")
            return nil
        }
        return read(&self, &keys, key)
    }

    // MARK: Tables

    mutating func file(_ root: TOMLTable) -> ProjectFile {
        var keys = Keys(root, at: "")
        switch keys.value("version") {
        case .integer(projectFileVersion): break
        case .integer(let version): error("version", "version \(version) is not one this muto reads; it reads version \(projectFileVersion)")
        default: error("version", "is required, and must be \(projectFileVersion)")
        }
        var project = Project()
        let source = text(&keys, "source")
        if var timeline = table(&keys, "timeline") {
            project.segments = segments(&timeline)
            project.speed = number(&timeline, "speed") ?? project.speed
            reportUnread(timeline)
        }
        if var frame = table(&keys, "frame") {
            project.crop = crop(&frame)
            reportUnread(frame)
        }
        project.zoom = zoom(&keys)
        if var style = table(&keys, "caption_style") {
            project.captionStyle.x = number(&style, "x") ?? project.captionStyle.x
            project.captionStyle.y = number(&style, "y") ?? project.captionStyle.y
            project.captionStyle.size = number(&style, "size") ?? project.captionStyle.size
            project.captionStyle.color = text(&style, "color") ?? project.captionStyle.color
            reportUnread(style)
        }
        project.captions = captions(&keys)
        if var export = table(&keys, "export") {
            readExport(&export, into: &project)
            reportUnread(export)
        }
        // The file's own unknown keys are reported before the problems of its tables.
        let found = problems
        problems = []
        reportUnread(keys)
        problems += found
        return ProjectFile(source: source, project: project)
    }

    private mutating func segments(_ timeline: inout Keys) -> [TimeRange]? {
        guard let value = timeline.value("segments") else { return nil }
        guard case .array(let items) = value else {
            error(timeline.path("segments"), "must be a list of [start, end] in seconds")
            return nil
        }
        var segments: [TimeRange] = []
        for (index, item) in items.enumerated() {
            let ends: [Double] = if case .array(let pair) = item {
                pair.compactMap {
                    switch $0 {
                    case .float(let number): number
                    case .integer(let number): Double(number)
                    default: nil
                    }
                }
            } else {
                []
            }
            if case .array(let pair) = item, pair.count == 2, ends.count == 2 {
                segments.append(TimeRange(start: Time(seconds: ends[0]), end: Time(seconds: ends[1])))
            } else {
                error("\(timeline.path("segments"))[\(index)]", "must be [start, end] in seconds")
            }
        }
        return segments
    }

    private mutating func crop(_ frame: inout Keys) -> PixelRect? {
        guard var crop = table(&frame, "crop") else { return nil }
        let x = required(&crop, "x") { $0.whole(&$1, $2) }
        let y = required(&crop, "y") { $0.whole(&$1, $2) }
        let width = required(&crop, "width") { $0.whole(&$1, $2) }
        let height = required(&crop, "height") { $0.whole(&$1, $2) }
        reportUnread(crop)
        guard let x, let y, let width, let height else { return nil }
        return PixelRect(x: x, y: y, width: width, height: height)
    }

    private mutating func captions(_ keys: inout Keys) -> [Caption] {
        guard let value = keys.value("captions") else { return [] }
        guard case .array(let items) = value, items.allSatisfy({ $0.table != nil }) else {
            error("captions", "must be given as [[captions]] tables")
            return []
        }
        var captions: [Caption] = []
        for (index, item) in items.enumerated() {
            guard let table = item.table else { continue }
            var caption = Keys(table, at: "captions[\(index)]")
            let text = required(&caption, "text") { $0.text(&$1, $2) }
            let start = required(&caption, "start") { $0.number(&$1, $2) }
            let end = required(&caption, "end") { $0.number(&$1, $2) }
            let x = number(&caption, "x")
            let y = number(&caption, "y")
            let size = number(&caption, "size")
            let color = self.text(&caption, "color")
            reportUnread(caption)
            guard let text, let start, let end else { continue }
            captions.append(Caption(
                text: text, range: TimeRange(start: Time(seconds: start), end: Time(seconds: end)), x: x, y: y, size: size, color: color
            ))
        }
        return captions
    }

    private mutating func zoom(_ keys: inout Keys) -> [ZoomRegion] {
        guard let value = keys.value("zoom") else { return [] }
        guard case .array(let items) = value, items.allSatisfy({ $0.table != nil }) else {
            error("zoom", "must be given as [[zoom]] tables")
            return []
        }
        var regions: [ZoomRegion] = []
        for (index, item) in items.enumerated() {
            guard let table = item.table else { continue }
            var region = Keys(table, at: "zoom[\(index)]")
            let start = required(&region, "start") { $0.number(&$1, $2) }
            let end = required(&region, "end") { $0.number(&$1, $2) }
            let scale = required(&region, "scale") { $0.number(&$1, $2) }
            var centre: (x: Double?, y: Double?) = (0.5, 0.5)
            if var center = self.table(&region, "center") {
                centre.x = required(&center, "x") { $0.number(&$1, $2) }
                centre.y = required(&center, "y") { $0.number(&$1, $2) }
                reportUnread(center)
            }
            let ease = number(&region, "ease") ?? ZoomRegion.defaultEase
            reportUnread(region)
            guard let start, let end, let scale, let x = centre.x, let y = centre.y else { continue }
            regions.append(ZoomRegion(
                range: TimeRange(start: Time(seconds: start), end: Time(seconds: end)), scale: scale, centerX: x, centerY: y, ease: ease
            ))
        }
        return regions
    }

    private mutating func readExport(_ export: inout Keys, into project: inout Project) {
        if let format = export.value("format"), format != .string("gif") { error(export.path("format"), "must be \"gif\"") }
        project.width = whole(&export, "width")
        project.height = whole(&export, "height")
        project.scale = number(&export, "scale")
        switch export.value("fps") {
        case nil: break
        case .float(let rate): project.fps = .fixed(rate)
        case .integer(let rate): project.fps = .fixed(Double(rate))
        case .string("source"): project.fps = .source
        default: error(export.path("fps"), "must be a number or \"source\"")
        }
        if let loop = export.value("loop") {
            if case .string(let name) = loop, let mode = LoopMode(rawValue: name) {
                project.loop = mode
            } else {
                error(export.path("loop"), "must be \"none\", \"forever\" or \"palindrome\"")
            }
        }
        project.quality = whole(&export, "quality") ?? project.quality
        for key in ["encoder", "advanced"] where export.value(key) != nil {
            problems.append(Problem(severity: .warning, keyPath: export.path(key), message: "is not used by this version of muto"))
        }
    }
}

/// The file's text for a project. Settings are spelled out even where they are the defaults, so that the file says what it does.
public func encodeProjectFile(_ file: ProjectFile) -> String {
    let project = file.project
    var root = TOMLTable()
    root["version"] = .integer(projectFileVersion)
    root["source"] = file.source.map(TOMLValue.string)

    var timeline = TOMLTable()
    timeline["segments"] = project.segments.map { .array($0.map { .array([.float($0.start.seconds), .float($0.end.seconds)]) }) }
    timeline["speed"] = .float(project.speed)
    root["timeline"] = .table(timeline)

    if let crop = project.crop {
        var rect = TOMLTable()
        rect["x"] = .integer(crop.x)
        rect["y"] = .integer(crop.y)
        rect["width"] = .integer(crop.width)
        rect["height"] = .integer(crop.height)
        var frame = TOMLTable()
        frame["crop"] = .table(rect)
        root["frame"] = .table(frame)
    }

    if !project.zoom.isEmpty {
        root["zoom"] = .array(project.zoom.map { .table(table(of: $0)) })
    }
    if !project.captions.isEmpty || project.captionStyle != CaptionStyle() {
        var style = TOMLTable()
        style["x"] = .float(project.captionStyle.x)
        style["y"] = .float(project.captionStyle.y)
        style["size"] = .float(project.captionStyle.size)
        style["color"] = .string(project.captionStyle.color)
        root["caption_style"] = .table(style)
    }
    if !project.captions.isEmpty {
        root["captions"] = .array(project.captions.map { .table(table(of: $0)) })
    }
    root["export"] = .table(exportTable(of: project))
    return tomlText(of: root)
}

private func table(of region: ZoomRegion) -> TOMLTable {
    var center = TOMLTable()
    center["x"] = .float(region.centerX)
    center["y"] = .float(region.centerY)
    var table = TOMLTable()
    table["start"] = .float(region.range.start.seconds)
    table["end"] = .float(region.range.end.seconds)
    table["scale"] = .float(region.scale)
    table["center"] = .table(center)
    table["ease"] = .float(region.ease)
    return table
}

private func table(of caption: Caption) -> TOMLTable {
    var table = TOMLTable()
    table["start"] = .float(caption.range.start.seconds)
    table["end"] = .float(caption.range.end.seconds)
    table["text"] = .string(caption.text)
    table["x"] = caption.x.map(TOMLValue.float)
    table["y"] = caption.y.map(TOMLValue.float)
    table["size"] = caption.size.map(TOMLValue.float)
    table["color"] = caption.color.map(TOMLValue.string)
    return table
}

private func exportTable(of project: Project) -> TOMLTable {
    var export = TOMLTable()
    export["format"] = .string("gif")
    export["width"] = project.width.map(TOMLValue.integer)
    export["height"] = project.height.map(TOMLValue.integer)
    export["scale"] = project.scale.map(TOMLValue.float)
    switch project.fps {
    case .fixed(let rate): export["fps"] = .float(rate)
    case .source: export["fps"] = .string("source")
    case nil: break
    }
    export["loop"] = .string(project.loop.rawValue)
    export["quality"] = .integer(project.quality)
    return export
}
