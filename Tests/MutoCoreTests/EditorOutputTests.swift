// ABOUTME: Tests for Editor: setting the output's size and frame rate, each as one undo step.
// ABOUTME: Also covers the names these edits have as actions.

import MutoCore
import Testing

/// A 10 second source of 640 by 360 at 25 fps.
@MainActor
private func makeEditor() -> Editor {
    Editor(source: SourceInfo(duration: Time(seconds: 10), pixelSize: PixelSize(width: 640, height: 360), nominalFrameRate: 25))
}

@Suite("Editor: output settings")
@MainActor
struct EditorOutputTests {
    @Test("the output is the size of the source until a size is set")
    func sourceSize() {
        #expect(makeEditor().outputSize == PixelSize(width: 640, height: 360))
    }

    @Test("setting a width keeps the frame's shape")
    func width() {
        let editor = makeEditor()
        editor.setOutputWidth(320)
        #expect(editor.outputSize == PixelSize(width: 320, height: 180))
        #expect(editor.project.width == 320)
    }

    @Test("setting a height, a width or a scale replaces whichever was set before")
    func replaces() {
        let editor = makeEditor()
        editor.setOutputWidth(320)
        editor.setOutputHeight(90)
        #expect(editor.project == Project(height: 90))
        editor.setOutputScale(0.25)
        #expect(editor.project == Project(scale: 0.25))
        editor.setOutputWidth(100)
        #expect(editor.project == Project(width: 100))
    }

    @Test("a size is kept between one pixel and the size of the source")
    func clamped() {
        let editor = makeEditor()
        editor.setOutputWidth(0)
        #expect(editor.outputSize == PixelSize(width: 1, height: 1))
        editor.setOutputHeight(5000)
        #expect(editor.outputSize == PixelSize(width: 640, height: 360))
        editor.setOutputScale(3)
        #expect(editor.outputSize == PixelSize(width: 640, height: 360))
    }

    @Test("setting the size of the source clears the size settings")
    func cleared() {
        let editor = makeEditor()
        editor.setOutputWidth(320)
        editor.setOutputWidth(640)
        #expect(editor.project == Project())
        editor.setOutputScale(0.5)
        editor.setOutputScale(1)
        #expect(editor.project == Project())
    }

    @Test("the frame rate is the default for the source until one is set, and can be put back")
    func frameRate() {
        let editor = makeEditor()
        #expect(editor.frameRate == 25)
        editor.setFrameRate(10)
        #expect(editor.frameRate == 10)
        #expect(editor.project.fps == .fixed(10))
        editor.setFrameRate(nil)
        #expect(editor.project == Project())
    }

    @Test("the loop mode is set, as one undo step")
    func loop() {
        let editor = makeEditor()
        editor.setLoop(.palindrome)
        #expect(editor.project == Project(loop: .palindrome))
        editor.undo()
        #expect(editor.project == Project())
    }

    @Test("quality is kept between 1 and 100")
    func quality() {
        let editor = makeEditor()
        editor.setQuality(70)
        #expect(editor.project == Project(quality: 70))
        editor.setQuality(0)
        #expect(editor.project.quality == 1)
        editor.setQuality(250)
        #expect(editor.project.quality == 100)
    }

    @Test("speed is kept between 0.25 and 4, and is named in text as an action")
    func speed() {
        let editor = makeEditor()
        editor.setSpeed(2)
        #expect(editor.project == Project(speed: 2))
        editor.setSpeed(0.1)
        #expect(editor.project.speed == 0.25)
        editor.setSpeed(9)
        #expect(editor.project.speed == 4)
        #expect(EditorAction(name: "speed", values: [1.5]) == .setSpeed(1.5))
        #expect(EditorAction(name: "speed", values: []) == nil)
        editor.perform(.setSpeed(0.5))
        #expect(editor.project == Project(speed: 0.5))
    }

    @Test("loop and quality are named in text as actions")
    func loopAndQualityActions() {
        #expect(EditorAction(name: "loop-none", values: []) == .setLoop(.none))
        #expect(EditorAction(name: "loop-forever", values: []) == .setLoop(.forever))
        #expect(EditorAction(name: "loop-palindrome", values: []) == .setLoop(.palindrome))
        #expect(EditorAction(name: "quality", values: [70]) == .setQuality(70))
        #expect(EditorAction(name: "quality", values: [70.5]) == nil)
        let editor = makeEditor()
        editor.perform(.setLoop(.none))
        editor.perform(.setQuality(60))
        #expect(editor.project == Project(loop: LoopMode.none, quality: 60))
    }

    @Test("each setting is one undo step, and tells the observer")
    func undo() {
        let editor = makeEditor()
        var changes = 0
        editor.onChange = { changes += 1 }
        editor.setOutputWidth(320)
        editor.setFrameRate(10)
        #expect(changes == 2)
        editor.undo()
        #expect(editor.project == Project(width: 320))
        editor.undo()
        #expect(editor.project == Project())
    }

    @Test("output settings are named in text as actions")
    func actions() {
        #expect(EditorAction(name: "width", values: [320]) == .setOutputWidth(320))
        #expect(EditorAction(name: "height", values: [180]) == .setOutputHeight(180))
        #expect(EditorAction(name: "scale", values: [0.5]) == .setOutputScale(0.5))
        #expect(EditorAction(name: "fps", values: [12.5]) == .setFrameRate(.fixed(12.5)))
        #expect(EditorAction(name: "fps", values: []) == .setFrameRate(nil))
        let editor = makeEditor()
        editor.perform(.setOutputScale(0.5))
        editor.perform(.setFrameRate(.fixed(5)))
        #expect(editor.project == Project(fps: 5, scale: 0.5))
    }
}
