// ABOUTME: Entry point of the Muto app and its composition root.
// ABOUTME: The only place that wires Core to adapters and views, and that starts the dev server.

import MutoCore
import SwiftUI
#if DEBUG
import MutoDevHTTP
#endif

@main
struct MutoApp: App {
    @State private var model: AppModel
    #if DEBUG
    private let devServer: DevHTTPServer?
    #endif

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        #if DEBUG
        devServer = CommandLine.arguments.contains("--dev") ? Self.startDevServer(for: model) : nil
        #endif
    }

    #if DEBUG
    private static func startDevServer(for model: AppModel) -> DevHTTPServer? {
        do {
            let server = try DevHTTPServer(surface: AppDevSurface(model: model))
            server.start()
            NSLog("muto dev HTTP listening on localhost:\(DevHTTPServer.defaultPort)")
            return server
        } catch {
            NSLog("muto dev HTTP failed to start: \(error)")
            return nil
        }
    }
    #endif

    var body: some Scene {
        Window("Muto", id: "main") {
            ContentView(model: model)
                // A file opened with Muto from Finder, or dropped on its Dock icon, arrives here.
                .onOpenURL { model.openReportingErrors($0) }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open…") { model.chooseSource() }
                    .keyboardShortcut("o")
                Button("Export…") { model.chooseExportDestination() }
                    .keyboardShortcut("e")
                    .disabled(!model.hasSource)
                Button("Import Subtitles…") { model.chooseSubtitles() }
                    .disabled(!model.hasSource)
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Undo") { model.perform(.undo) }
                    .keyboardShortcut("z")
                    .disabled(!model.canUndo)
                Button("Redo") { model.perform(.redo) }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!model.canRedo)
            }
            CommandGroup(before: .toolbar) {
                Button(model.showsSettings ? "Hide Settings" : "Show Settings") { model.showsSettings.toggle() }
                    .keyboardShortcut("i")
                    .disabled(!model.hasSource)
                Button(model.previewEnlarges ? "Show at Full Size" : "Enlarge to Fill Window") { model.previewEnlarges.toggle() }
                    .keyboardShortcut("0")
                    .disabled(!model.hasSource)
                Button(model.wantsExactPreview ? "Show Source Preview" : "Show GIF Preview") { model.wantsExactPreview.toggle() }
                    .keyboardShortcut("g", modifiers: [])
                    .disabled(model.isTyping || !model.hasSource || model.tool == .crop)
            }
            CommandMenu("Playback") {
                Button(model.isPlaying ? "Pause" : "Play") { model.setPlaying(!model.isPlaying) }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(model.isTyping)
                Button(model.soundIsOn ? "Turn Sound Off" : "Turn Sound On") { model.soundIsOn.toggle() }
                    .keyboardShortcut("m", modifiers: [])
                    .disabled(model.isTyping || !model.hasSound)
                Button("Step Forward") { model.perform(.step(frames: 1)) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                    .disabled(model.isTyping)
                Button("Step Back") { model.perform(.step(frames: -1)) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .disabled(model.isTyping)
            }
            CommandMenu("Trim") {
                Button("Set Start at Playhead") { model.perform(.setTrimStartAtPlayhead) }
                    .keyboardShortcut("i", modifiers: [])
                    .disabled(model.isTyping)
                Button("Set End at Playhead") { model.perform(.setTrimEndAtPlayhead) }
                    .keyboardShortcut("o", modifiers: [])
                    .disabled(model.isTyping)
            }
            CommandMenu("Segment") {
                Button("Select Tool") { model.tool = .select }
                    .keyboardShortcut("a", modifiers: [])
                    .disabled(model.isTyping)
                Button("Blade Tool") { model.tool = .blade }
                    .keyboardShortcut("b", modifiers: [])
                    .disabled(model.isTyping)
                Button("Crop Tool") { model.tool = .crop }
                    .keyboardShortcut("c", modifiers: [])
                    .disabled(model.isTyping || !model.hasSource)
                Button("Text Tool") { model.tool = .text }
                    .keyboardShortcut("t", modifiers: [])
                    .disabled(model.isTyping || !model.hasSource)
                Button("Select All Captions") { model.selectAllCaptions() }
                    // While text is typed, Command-A is left to the text field, where it selects the text.
                    .keyboardShortcut(model.isTyping ? nil : KeyboardShortcut("a"))
                    .disabled(model.isTyping || model.captions.isEmpty)
                Divider()
                Button("Split at Playhead") { model.perform(.splitAtPlayhead) }
                    .keyboardShortcut("b")
                Button(model.deleteLabel) { model.perform(.deleteSelection) }
                    .keyboardShortcut(.delete, modifiers: [])
                    .disabled(model.isTyping || !model.canDeleteSelection)
            }
        }
    }
}
