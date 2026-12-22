// ABOUTME: Entry point of the Muto app and its composition root.
// ABOUTME: The only place that wires Core to adapters and views, and that starts the dev server.

import MutoCore
import SwiftUI
#if DEBUG
import MutoDevHTTP
#endif

@main
struct MutoApp: App {
    @State private var windows: Windows
    /// The front window's model, which the menus act on.
    private var model: AppModel { windows.current }
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow
    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG
    private let devServer: DevHTTPServer?
    #endif

    init() {
        let windows = Windows()
        _windows = State(initialValue: windows)
        AppDelegate.windows = windows
        // Each edit has a window of its own size, which a tab would not let it keep.
        NSWindow.allowsAutomaticWindowTabbing = false
        // A window the system brought back at launch would have nothing open in it, so its saved windows are not read:
        // every launch starts with one edit window.
        UserDefaults.standard.register(defaults: ["ApplePersistenceIgnoreState": true, "NSQuitAlwaysKeepsWindows": false])
        #if DEBUG
        devServer = CommandLine.arguments.contains("--dev") ? Self.startDevServer(for: windows) : nil
        #endif
    }

    #if DEBUG
    private static func startDevServer(for windows: Windows) -> DevHTTPServer? {
        do {
            let server = try DevHTTPServer(surface: AppDevSurface(windows: windows))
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
        WindowGroup("Muto", id: AppModel.editWindowID) {
            EditWindow(windows: windows)
        }
        // A file sent to the app is opened by the app delegate, in the window the list of windows says.
        // Left to itself the group would make an empty window for each one as well.
        .handlesExternalEvents(matching: [])
        // The app itself says how to make a window, since a launch that opens a file starts with no window to say it.
        .onChange(of: scenePhase, initial: true) {
            windows.canOpenWindows { openWindow(id: AppModel.editWindowID) }
        }
        .commands {
            CommandGroup(after: .appSettings) { InstallCommand() }
            CommandGroup(after: .newItem) {
                Button("Open…") { windows.chooseSource() }
                    .keyboardShortcut("o")
                Button("Open Link…") { windows.askForLink() }
                    .keyboardShortcut("l")
                Menu("Open Recent") {
                    ForEach(model.recentFiles, id: \.self) { file in
                        Button(file.lastPathComponent) { windows.open(file) }
                    }
                    Divider()
                    Button("Clear Menu") { windows.clearRecentFiles() }
                        .disabled(model.recentFiles.isEmpty)
                }
                Button("Save Project") { model.saveProject() }
                    .keyboardShortcut("s")
                    .disabled(!model.hasSource)
                Button("Save Project As…") { model.chooseProjectDestination() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(!model.hasSource)
                Button("Export…") { model.chooseExportDestination() }
                    .keyboardShortcut("e")
                    .disabled(!model.hasSource || model.exportProgress != nil)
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
            // The system's Copy would keep Command-C while it is disabled, so these items stand in for the system's:
            // while text is typed they act on the text, and otherwise Copy copies the output.
            CommandGroup(replacing: .pasteboard) {
                Button("Cut") { NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil) }
                    .keyboardShortcut("x")
                    .disabled(!model.isTyping)
                Button(model.isTyping ? "Copy" : "Copy GIF") {
                    if model.isTyping { NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil) } else { model.copyOutput() }
                }
                .keyboardShortcut("c")
                .disabled(!model.isTyping && (!model.hasSource || model.exportProgress != nil))
                Button("Paste") { NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil) }
                    .keyboardShortcut("v")
                    .disabled(!model.isTyping)
                Button("Select All") { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
                    .keyboardShortcut(model.isTyping ? KeyboardShortcut("a") : nil)
                    .disabled(!model.isTyping)
            }
            CommandGroup(before: .toolbar) {
                Button(model.showsSettings ? "Hide Settings" : "Show Settings") { model.showsSettings.toggle() }
                    .keyboardShortcut("i")
                    .disabled(!model.hasSource)
                Button(model.previewEnlarges ? "Show at Full Size" : "Enlarge to Fill Window") { model.previewEnlarges.toggle() }
                    .keyboardShortcut("0")
                    .disabled(!model.hasSource)
                Button(model.wantsGIFPreview ? "Show Source Preview" : "Show GIF Preview") { model.wantsGIFPreview.toggle() }
                    .keyboardShortcut("g", modifiers: [])
                    .disabled(model.isTyping || !model.hasSource || model.tool == .crop)
            }
            CommandMenu("Playback") {
                Button(model.isPlaying ? "Pause" : "Play") { model.setPlaying(!model.isPlaying) }
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(model.isTyping || !model.hasSource)
                Button(model.soundIsOn ? "Turn Sound Off" : "Turn Sound On") { model.soundIsOn.toggle() }
                    .keyboardShortcut("m", modifiers: [])
                    .disabled(model.isTyping || !model.hasSound)
                Divider()
                Button("Step Forward") { model.perform(.step(frames: 1)) }
                    .keyboardShortcut(.rightArrow, modifiers: [])
                    .disabled(model.isTyping || !model.hasSource)
                Button("Step Back") { model.perform(.step(frames: -1)) }
                    .keyboardShortcut(.leftArrow, modifiers: [])
                    .disabled(model.isTyping || !model.hasSource)
                Divider()
                ShuttleCommands(model: model)
            }
            CommandMenu("Clip") {
                Button("Set Start at Playhead") { model.perform(.setTrimStartAtPlayhead) }
                    .keyboardShortcut("i", modifiers: [])
                    .disabled(model.isTyping || !model.hasSource)
                Button("Set End at Playhead") { model.perform(.setTrimEndAtPlayhead) }
                    .keyboardShortcut("o", modifiers: [])
                    .disabled(model.isTyping || !model.hasSource)
                Button("Split at Playhead") { model.perform(.splitAtPlayhead) }
                    .keyboardShortcut("b")
                    .disabled(!model.hasSource)
                Divider()
                Button("Select All Captions") { model.selectAllCaptions() }
                    // While text is typed, Command-A is left to the text field, where it selects the text.
                    .keyboardShortcut(model.isTyping ? nil : KeyboardShortcut("a"))
                    .disabled(model.isTyping || model.captions.isEmpty)
                Button(model.deleteLabel) { model.perform(.deleteSelection) }
                    .keyboardShortcut(.delete, modifiers: [])
                    .disabled(model.isTyping || !model.canDeleteSelection)
            }
            CommandGroup(replacing: .help) { HelpCommand() }
            CommandMenu("Tools") {
                ForEach(EditTool.allCases, id: \.self) { tool in
                    Toggle(tool.menuTitle, isOn: Binding(get: { model.tool == tool }, set: { _ in model.tool = tool }))
                        .keyboardShortcut(tool.key, modifiers: [])
                        .disabled(model.isTyping || !model.hasSource)
                }
            }
        }
        Window("Muto Help", id: HelpCommand.windowID) { HelpWindow() }
            .windowResizability(.contentSize)
            // Without this the Help window comes up for a file sent to the app, since the edit windows decline it.
            .handlesExternalEvents(matching: [])
        Settings { PreferencesView(model: model) }
    }
}
