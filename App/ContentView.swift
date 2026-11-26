// ABOUTME: The window's layout: preview with the settings panel over it, a transport row, and the timeline bar.
// ABOUTME: It reads the model and forwards user input as editor actions.

import MutoCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    let model: AppModel
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        VStack(spacing: 0) {
            preview
            if model.showsCaptionRow { CaptionBar(model: model) }
            transport
            if model.showsCaptionTrack {
                CaptionTrack(model: model)
                    .frame(height: 22)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 3)
            }
            TimelineBar(model: model)
                .frame(height: 68)
                .padding(.horizontal, 12)
            Text(selectionHint)
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .frame(height: 16)
                .padding(.bottom, 8)
            if let message = model.errorMessage {
                Text(message)
                    .foregroundStyle(.red)
                    .padding(.bottom, 8)
            }
        }
        .frame(minWidth: 640, minHeight: 440)
        .background(Color(white: 0.11))
        .preferredColorScheme(.dark)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.openReportingErrors(url)
            return true
        }
    }

    private var preview: some View {
        ZStack {
            Color.black
            if let image = model.previewImage {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFit()
            } else if !model.hasSource {
                Text("Drop a video or GIF here, or press ⌘O")
                    .foregroundStyle(.secondary)
            }
        }
        .overlay {
            if model.tool == .crop { CropOverlay(model: model) }
            if model.tool == .text { CaptionOverlay(model: model) }
        }
        .overlay(alignment: .topTrailing) {
            // The panel would cover part of the frame being cropped.
            if model.showsSettings, model.hasSource, model.tool != .crop {
                SettingsPanel(model: model)
                    .padding(12)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // A click on the preview also takes the keyboard back from a text field.
            NSApp.keyWindow?.makeFirstResponder(nil)
            if model.hasSource, model.tool == .select || model.tool == .blade { model.setPlaying(!model.isPlaying) }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
            model.previewArea = PointSize(width: size.width, height: size.height)
            model.displayScale = displayScale
        }
    }

    private var selectionTint: Color { Color(nsColor: TimelineBarView.selectionColor) }

    private var transport: some View {
        HStack(spacing: 12) {
            Button {
                model.setPlaying(!model.isPlaying)
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 16)
            }
            .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
            .disabled(!model.hasSource)

            Text("\(timecode(model.playhead)) / \(timecode(model.duration))")
                .monospacedDigit()
            Picker("Tool", selection: Binding(get: { model.tool }, set: { model.tool = $0 })) {
                Text("Select").tag(EditTool.select)
                Text("Blade").tag(EditTool.blade)
                Text("Crop").tag(EditTool.crop)
                Text("Text").tag(EditTool.text)
            }
            .pickerStyle(.segmented)
            .tint(selectionTint)
            .labelsHidden()
            .fixedSize()
            .disabled(!model.hasSource)
            Spacer()
            Text(editSummary)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            if let progress = model.exportProgress {
                ProgressView(value: progress)
                    .frame(width: 80)
                Text("\(Int((progress * 100).rounded(.down)))%")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Button {
                model.showsSettings.toggle()
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .accessibilityLabel(model.showsSettings ? "Hide Settings" : "Show Settings")
            .disabled(!model.hasSource)
            Button("Export…") { model.chooseExportDestination() }
                .buttonStyle(.borderedProminent)
                .tint(selectionTint)
                .disabled(!model.hasSource || model.exportProgress != nil)
        }
        .padding(12)
    }

    /// The output's length, its size in pixels and its size in bytes,
    /// with the scale it is shown at when that is not full size.
    private var editSummary: String {
        guard let size = model.outputSize else { return "" }
        let length = model.outputDuration?.seconds ?? 0
        let percent = Int((model.previewScale * 100).rounded())
        let shown = percent == 100 ? "" : String(format: " \u{00B7} shown at %d%%", percent)
        return String(format: "%.2fs @ %d\u{00D7}%d", length, size.width, size.height) + outputBytes + shown
    }

    /// The size as in "5.3 MB", or "\u{2248} 5.3 MB" for an estimate, followed by an ellipsis while a newer one is being worked out.
    private var outputBytes: String {
        let measure = model.outputMeasure
        guard let bytes = measure.bytes else { return "" }
        // No-break spaces, so the size stays on one line when the summary wraps.
        let size = Int64(bytes).formatted(.byteCount(style: .file)).replacingOccurrences(of: " ", with: "\u{00A0}")
        return " \u{00B7} " + (measure.isExact ? "" : "\u{2248}\u{00A0}") + size + (measure.isCurrent ? "" : "\u{2026}")
    }

    /// Describes the selected segment, or how to split when nothing is selected.
    private var selectionHint: String {
        guard model.hasSource else { return "" }
        if model.tool == .crop { return "Drag the rectangle, an edge or a corner \u{00B7} Return applies \u{00B7} Escape cancels" }
        if model.selectedCaptions.count > 1 {
            return "\(model.selectedCaptions.count) captions selected \u{00B7} size and colour change for all of them \u{00B7} \u{232B} to delete"
        }
        if let caption = model.selectedCaption, model.captions.indices.contains(caption) {
            let length = String(format: "%.2f s", model.captions[caption].range.duration.seconds)
            return "Caption \(caption + 1) of \(model.captions.count) selected \u{00B7} \(length) \u{00B7} drag it on the preview or on its track \u{00B7} Command-click another to select both"
        }
        if model.tool == .text { return "Click the preview to add a caption at the playhead, or double-click the caption track \u{00B7} click a caption to type in it" }
        let segments = model.segments
        if let cut = model.selectedCut, model.cuts.indices.contains(cut) {
            return String(format: "Cut selected \u{00B7} %.2f s \u{00B7} \u{232B} or double-click to restore", model.cuts[cut].duration.seconds)
        }
        guard let index = model.selectedSegment, segments.indices.contains(index) else {
            return model.tool == .blade ? "Click a segment to split it; hold Command to keep the blade" : "Drag a grabber to trim; hold still while dragging to magnify"
        }
        let length = String(format: "%.2f s", segments[index].duration.seconds)
        let hint = segments.count > 1 ? " \u{00B7} \u{232B} to delete" : ""
        return "Segment \(index + 1) of \(segments.count) selected \u{00B7} \(length)\(hint)"
    }

    private func timecode(_ time: Time) -> String {
        let minutes = Int(time.seconds) / 60
        return String(format: "%d:%05.2f", minutes, time.seconds - Double(minutes * 60))
    }
}
