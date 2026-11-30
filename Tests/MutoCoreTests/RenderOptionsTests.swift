// ABOUTME: Tests for turning command-line option text into a project, and for the default output name.
// ABOUTME: The CLI itself only forwards strings to these functions.

import Foundation
import MutoCore
import Testing

@Suite("Render options")
struct RenderOptionsTests {
    @Test("a time range is written start:end in seconds")
    func timeRange() throws {
        #expect(try parseTimeRange("1.5:4") == TimeRange(start: Time(seconds: 1.5), end: Time(seconds: 4)))
    }

    @Test("an omitted start means the beginning, and an omitted end means the end of the source")
    func openEnds() throws {
        #expect(try parseTimeRange(":4") == TimeRange(start: .zero, end: Time(seconds: 4)))
        #expect(try parseTimeRange("2:") == TimeRange(start: Time(seconds: 2), end: Time(seconds: .infinity)))
    }

    @Test("text that is not a time range is rejected", arguments: ["", "4", "a:b", "1:2:3", "1:x"])
    func malformed(text: String) {
        #expect(throws: OptionError.self) { try parseTimeRange(text) }
    }

    @Test("options with no values give the default project")
    func defaults() throws {
        #expect(try RenderOptions().project() == Project())
    }

    @Test("trim becomes the project's one segment, with the other options carried over")
    func mapped() throws {
        let options = RenderOptions(trim: "2:6.5", fps: "20", loop: "none", quality: 70)
        let expected = Project(
            segments: [TimeRange(start: Time(seconds: 2), end: Time(seconds: 6.5))], fps: 20, loop: .none, quality: 70
        )
        #expect(try options.project() == expected)
    }

    @Test("each segment option becomes one of the project's segments, in the order given")
    func segments() throws {
        let expected = Project(segments: [
            TimeRange(start: Time(seconds: 6), end: Time(seconds: 12.4)),
            TimeRange(start: .zero, end: Time(seconds: 4.1))
        ])
        #expect(try RenderOptions(segments: ["6:12.4", ":4.1"]).project() == expected)
    }

    @Test("segments and a trim are not given together")
    func segmentsWithTrim() {
        #expect(throws: OptionError.self) { try RenderOptions(trim: "1:2", segments: ["3:4"]).project() }
    }

    @Test("a segment that is not a time range is rejected")
    func malformedSegment() {
        #expect(throws: OptionError.self) { try RenderOptions(segments: ["1:2", "later"]).project() }
    }

    @Test("a width, height and scale are carried over to the project")
    func size() throws {
        #expect(try RenderOptions(width: 320, height: 180).project() == Project(width: 320, height: 180))
        #expect(try RenderOptions(scale: 0.5).project() == Project(scale: 0.5))
    }

    @Test("a speed is carried over to the project")
    func speed() throws {
        #expect(try RenderOptions(speed: 2).project() == Project(speed: 2))
    }

    @Test("a crop is written x,y,width,height in source pixels")
    func crop() throws {
        #expect(try RenderOptions(crop: "100,50,320,180").project() == Project(crop: PixelRect(x: 100, y: 50, width: 320, height: 180)))
    }

    @Test("text that is not four whole numbers is not a crop", arguments: ["", "1,2,3", "1,2,3,4,5", "a,b,c,d", "1.5,2,3,4"])
    func badCrop(text: String) {
        #expect(throws: OptionError.self) { try RenderOptions(crop: text).project() }
    }

    @Test("the frame rate may be the word source")
    func sourceFrameRate() throws {
        #expect(try RenderOptions(fps: "source").project() == Project(fps: .source))
    }

    @Test("a frame rate that is neither a number nor source is rejected")
    func badFrameRate() {
        #expect(throws: OptionError.self) { try RenderOptions(fps: "fast").project() }
    }

    @Test("palindrome is a loop mode")
    func palindrome() throws {
        #expect(try RenderOptions(loop: "palindrome").project() == Project(loop: .palindrome))
    }

    @Test("an unknown loop mode is rejected")
    func unknownLoop() {
        #expect(throws: OptionError.self) { try RenderOptions(loop: "sideways").project() }
    }

    @Test("the default output sits beside the source with -muto added to its name")
    func defaultOutput() {
        let source = URL(fileURLWithPath: "/Users/me/clips/deploy demo.mp4")
        #expect(defaultOutputURL(forSource: source, fileExtension: "gif").path == "/Users/me/clips/deploy demo-muto.gif")
    }

    @Test("a name no file has is kept, and one that is taken gets the first number from 2 that is free")
    func unusedName() {
        let wanted = URL(fileURLWithPath: "/Users/me/clips/demo-muto.gif")
        #expect(unusedURL(startingFrom: wanted) { _ in false } == wanted)
        #expect(unusedURL(startingFrom: wanted) { $0 == wanted }.path == "/Users/me/clips/demo-muto 2.gif")
        let taken: Set = ["demo-muto.gif", "demo-muto 2.gif", "demo-muto 3.gif"]
        #expect(unusedURL(startingFrom: wanted) { taken.contains($0.lastPathComponent) }.path == "/Users/me/clips/demo-muto 4.gif")
    }

    @Test("a caption is written start:end:text, and its text may hold colons")
    func caption() throws {
        #expect(try parseCaption("1:2.5:Hello") == Caption(text: "Hello", range: TimeRange(start: Time(seconds: 1), end: Time(seconds: 2.5))))
        #expect(try parseCaption(":3:At 10:30").text == "At 10:30")
    }

    @Test("text that is not a caption is rejected", arguments: ["", "1:2", "1:2:", "a:b:text"])
    func notACaption(text: String) {
        #expect(throws: OptionError.self) { try parseCaption(text) }
    }

    @Test("captions and their shared style become part of the project")
    func captionOptions() throws {
        var options = RenderOptions()
        options.captions = ["0:1:One", "1:2:Two"]
        options.captionSize = 0.12
        options.captionColor = "#FFFF00"
        options.captionPosition = "0.5,0.1"
        let project = try options.project()
        #expect(project.captions.map(\.text) == ["One", "Two"])
        #expect(project.captionStyle == CaptionStyle(x: 0.5, y: 0.1, size: 0.12, color: "#FFFF00"))
    }

    @Test("captions read from a subtitle file come before those written out")
    func subtitleOptions() throws {
        var options = RenderOptions()
        options.subtitles = [Caption(text: "From the file", range: TimeRange(start: Time(seconds: 5), end: Time(seconds: 6)))]
        options.captions = ["0:1:One"]
        #expect(try options.project().captions.map(\.text) == ["From the file", "One"])
    }

    @Test("options given over a project change what they name and leave the rest")
    func overAProject() throws {
        let base = Project(
            segments: [TimeRange(start: .zero, end: Time(seconds: 2))], speed: 2, crop: PixelRect(x: 0, y: 0, width: 100, height: 50),
            captions: [Caption(text: "kept", range: TimeRange(start: .zero, end: Time(seconds: 1)))],
            captionStyle: CaptionStyle(size: 0.2), fps: .fixed(10), loop: .palindrome, quality: 50, width: 80
        )
        #expect(try RenderOptions().project(over: base) == base)
        var options = RenderOptions(trim: "1:3", quality: 70)
        options.captionColor = "#FF0000"
        var expected = base
        expected.segments = [TimeRange(start: Time(seconds: 1), end: Time(seconds: 3))]
        expected.quality = 70
        expected.captionStyle.color = "#FF0000"
        #expect(try options.project(over: base) == expected)
    }

    @Test("a width, height or scale given over a project replaces all three of the project's")
    func sizeOverAProject() throws {
        let base = Project(width: 80, height: 40)
        #expect(try RenderOptions(scale: 0.5).project(over: base) == Project(scale: 0.5))
        #expect(try RenderOptions(height: 20).project(over: Project(scale: 0.5)) == Project(height: 20))
    }

    @Test("captions given over a project replace the project's")
    func captionsOverAProject() throws {
        let base = Project(captions: [Caption(text: "old", range: TimeRange(start: .zero, end: Time(seconds: 1)))])
        var options = RenderOptions()
        options.captions = ["0:1:new"]
        #expect(try options.project(over: base).captions.map(\.text) == ["new"])
    }

    @Test("a source named in a project file is found from the file's folder, unless its path is absolute")
    func sourceBesideProjectFile() {
        let file = URL(fileURLWithPath: "/Users/me/edits/demo.toml")
        #expect(sourceURL(named: "clips/demo.mp4", inProjectFileAt: file).path == "/Users/me/edits/clips/demo.mp4")
        #expect(sourceURL(named: "../demo.mp4", inProjectFileAt: file).path == "/Users/me/demo.mp4")
        #expect(sourceURL(named: "/Volumes/media/demo.mp4", inProjectFileAt: file).path == "/Volumes/media/demo.mp4")
    }

    @Test("the default project file sits beside the source with the source's name and the muto extension")
    func defaultProjectFile() {
        let source = URL(fileURLWithPath: "/Users/me/clips/deploy demo.mp4")
        #expect(defaultProjectFileURL(forSource: source).path == "/Users/me/clips/deploy demo.muto")
    }

    @Test("a project file names a source in its own folder by name, and any other by its whole path")
    func sourceNameInProjectFile() {
        let source = URL(fileURLWithPath: "/Users/me/clips/demo.mp4")
        #expect(sourceName(of: source, inProjectFileAt: URL(fileURLWithPath: "/Users/me/clips/demo.muto")) == "demo.mp4")
        #expect(sourceName(of: source, inProjectFileAt: URL(fileURLWithPath: "/Users/me/edits/demo.muto")) == "/Users/me/clips/demo.mp4")
    }

    @Test("a caption position that is not two numbers is rejected", arguments: ["0.5", "a,b", "0.1,0.2,0.3"])
    func notAPosition(text: String) {
        var options = RenderOptions()
        options.captionPosition = text
        #expect(throws: OptionError.self) { try options.project() }
    }
}
