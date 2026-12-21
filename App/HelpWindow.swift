// ABOUTME: The Help window: what each tool does and the keyboard shortcuts, on one page.
// ABOUTME: Also the Help menu's item that opens it.

import SwiftUI

struct HelpWindow: View {
    private static let shortcuts: [(keys: String, does: String)] = [
        ("Space", "Play or pause"),
        ("\u{2190} \u{2192}", "Step one frame back or forward"),
        ("J  K  L", "Play backward, stop or play, or play forward; press J or L again to go faster"),
        ("M", "Turn sound off or on"),
        ("I  O", "Set the start or the end at the playhead"),
        ("\u{2318}B", "Split at the playhead"),
        ("\u{232B}", "Delete the selected segment, caption or zoom region"),
        ("\u{2318}A", "Select all captions"),
        ("G", "Switch between the GIF preview and the source preview"),
        ("\u{2318}0", "Enlarge the output to fill the window, or show it at full size"),
        ("\u{2318}I", "Show or hide the output's settings"),
        ("Return  Esc", "Apply or cancel a crop"),
        ("\u{2318}Z  \u{21E7}\u{2318}Z", "Undo or redo"),
        ("\u{2318}O", "Open a video, GIF, project or subtitle file"),
        ("\u{2318}L", "Open a YouTube video from its link"),
        ("\u{2318}S  \u{21E7}\u{2318}S", "Save the project, or save it as another file"),
        ("\u{2318}E", "Export the GIF"),
        ("\u{2318}C", "Copy the GIF")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Open a video or GIF, keep the part you want, and export it as a GIF. Drop a file on the window to open it.")
                    .fixedSize(horizontal: false, vertical: true)
                section("Tools") {
                    ForEach(EditTool.allCases, id: \.self) { tool in
                        row(String(tool.key.character).uppercased(), "\(tool.menuTitle): \(Self.use(of: tool))")
                    }
                }
                section("Keyboard") {
                    ForEach(Self.shortcuts, id: \.keys) { shortcut in
                        row(shortcut.keys, shortcut.does)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 520, height: 600)
    }

    private static func use(of tool: EditTool) -> String {
        switch tool {
        case .select: "drag a segment's grabbers on the timeline to trim it, and click a segment or a cut to select it."
        case .blade: "click the timeline to split a segment there. Delete a segment to cut it out."
        case .crop: "drag the rectangle on the preview to keep part of the frame."
        case .text: "click the preview to add a caption, drag a caption to move it, and set its text, size and color under the preview. "
            + "Drag an end of its bar on the caption track to change its length, and hold still while dragging to magnify the track. "
            + "A drag on one of several selected captions moves them all. Drop an SRT or json3 file on the window to import captions."
        case .zoom: "drag a corner of the rectangle inward to zoom in from the playhead, and drag a region's bar on the zoom track to move it in time, "
            + "or an end of the bar to change its length. Hold still while dragging an end to magnify the track."
        }
    }

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 16, verticalSpacing: 8) { rows() }
        }
    }

    private func row(_ keys: String, _ does: String) -> some View {
        GridRow {
            Text(keys)
                .font(.body.monospaced())
                .foregroundStyle(.secondary)
                .gridColumnAlignment(.trailing)
            Text(does)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The Help menu's item, in place of the system's, which leads to a help book the app does not have.
struct HelpCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Muto Help") { openWindow(id: HelpCommand.windowID) }
            .keyboardShortcut("?")
    }

    static let windowID = "help"
}
