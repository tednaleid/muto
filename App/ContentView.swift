// ABOUTME: The window's layout: preview with the settings panel over it, a transport row, and the timeline bar.
// ABOUTME: It reads the model and forwards user input as editor actions.

import MutoCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    let model: AppModel
    @Environment(\.displayScale) private var displayScale
    /// Whether the preview's scale is on show, which it is while the scale changes and for a moment after.
    @State private var showsScale = false
    @State private var hidesScale: Task<Void, Never>?
    /// Whether the pointer is over the corner of the preview where the scale is shown.
    @State private var hoversScale = false
    /// Counts the pointer's moves over the preview, which bring the pill back.
    @State private var pointerMoves = 0

    /// How long the preview's scale stays on show after it last changed.
    private static let scaleLinger = Duration.seconds(1.2)
    /// The part of the preview's top left corner where the pointer brings the scale up.
    private static let scaleCorner = CGSize(width: 170, height: 90)
    /// How far down the scale sits when the status pill is above it.
    private static let scaleDrop = 32.0

    var body: some View {
        VStack(spacing: 0) {
            preview
            if model.showsCaptionRow { CaptionBar(model: model) }
            transport
            if model.showsCaptionTrack {
                CaptionTrack(model: model)
                    .frame(height: AppModel.trackHeight)
                    .padding(.horizontal, 12)
                    .padding(.bottom, AppModel.trackGap)
            }
            if model.showsZoomTrack {
                ZoomTrack(model: model)
                    .frame(height: AppModel.trackHeight)
                    .padding(.horizontal, 12)
                    .padding(.bottom, AppModel.trackGap)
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
        }
        .frame(minWidth: 840, minHeight: 440)
        .modifier(DocumentWindow(model: model))
        .background(Color(white: 0.11))
        .preferredColorScheme(.dark)
        .alert(
            "Import subtitles?", isPresented: Binding(get: { model.subtitleOffer != nil }, set: { if !$0 { model.subtitleOffer = nil } }),
            presenting: model.subtitleOffer
        ) { url in
            Button("Import") { model.importSubtitles(from: url) }
            Button("Not Now", role: .cancel) {}
        } message: { url in
            Text("\(url.lastPathComponent) is beside this file. Its subtitles become captions, which can be edited or deleted like any other.")
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.openChosen(url)
            return true
        }
    }

    private var preview: some View {
        ZStack {
            Color.black
            if let image = model.previewImage, let size = model.previewedSize {
                // The image is sized from the room the preview is given. Sized from a stored measurement,
                // it would hold the preview at that size and the window could not be made smaller.
                GeometryReader { geometry in
                    let shown = model.previewRect(of: size, in: geometry.size)
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .frame(width: shown.width, height: shown.height)
                        .position(x: shown.midX, y: shown.midY)
                }
            } else if !model.hasSource {
                EmptyWindow(model: model)
            }
        }
        .overlay {
            if model.tool == .crop { CropOverlay(model: model) }
            if model.tool == .text { CaptionOverlay(model: model) }
            if model.tool == .zoom { ZoomOverlay(model: model) }
        }
        .overlay(alignment: .bottom) {
            if let notice = model.notice {
                NoticeBanner(notice: notice) { model.notice = nil }
            }
        }
        .overlay(alignment: .topLeading) {
            // The scale is a fact about the preview, so it is shown on it: while the window or the output changes size,
            // and while the pointer is over this corner, where a click switches between full size and filling the window.
            if let percent = previewPercent {
                Button {
                    model.previewEnlarges.toggle()
                } label: {
                    Text("Shown at \(percent)%")
                        .font(.body.weight(.medium))
                        .monospacedDigit()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.black.opacity(0.6), in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .help(model.previewEnlarges ? "Show at full size" : "Enlarge to fill the window")
                .padding(10)
                // The status pill has the corner itself, except with the crop tool, which has no status pill.
                .padding(.top, model.tool == .crop ? 0 : Self.scaleDrop)
                .opacity(showsScale || hoversScale ? 1 : 0)
                .animation(.easeOut(duration: 0.15), value: hoversScale)
            }
        }
        .onContinuousHover { phase in
            guard case .active(let point) = phase else {
                hoversScale = false
                return
            }
            pointerMoves += 1
            hoversScale = point.x < Self.scaleCorner.width && point.y < Self.scaleCorner.height
        }
        .onChange(of: previewPercent) { old, new in
            // Opening a source sets a scale; only a change from one scale to another is worth showing.
            guard old != nil, new != nil else { return }
            withAnimation(.easeOut(duration: 0.1)) { showsScale = true }
            hidesScale?.cancel()
            hidesScale = Task {
                try? await Task.sleep(for: Self.scaleLinger)
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.6)) { showsScale = false }
            }
        }
        .overlay(alignment: .topLeading) {
            if model.hasSource, model.tool != .crop {
                PreviewPill(model: model, pointerMoves: pointerMoves)
                    .padding(10)
            }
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
            let margin = 2 * AppModel.previewMargin
            model.previewArea = PointSize(width: max(size.width - margin, 0), height: max(size.height - margin, 0))
            model.displayScale = displayScale
        }
    }

    private var selectionTint: Color { Color(nsColor: TimelineBarView.selectionColor) }

    private var transport: some View {
        HStack(spacing: 9) {
            Button {
                model.setPlaying(!model.isPlaying)
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 16)
            }
            .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
            .disabled(!model.hasSource)
            if model.hasSound { SoundControl(model: model) }

            twoPart(timecode(model.playhead), "/ " + timecode(model.duration), alignment: .leading)
            Picker("Tool", selection: Binding(get: { model.tool }, set: { model.tool = $0 })) {
                Text("Select").tag(EditTool.select)
                Text("Blade").tag(EditTool.blade)
                Text("Crop").tag(EditTool.crop)
                Text("Text").tag(EditTool.text)
                Text("Zoom").tag(EditTool.zoom)
            }
            .pickerStyle(.segmented)
            .tint(selectionTint)
            .labelsHidden()
            .fixedSize()
            .disabled(!model.hasSource)
            Spacer()
            twoPart(outputSummary, model.measureSummary, alignment: .trailing)
                .foregroundStyle(.secondary)
            if let progress = model.exportProgress {
                ProgressView(value: progress)
                    .frame(width: 80)
                Text("\(Int((progress * 100).rounded(.down)))%")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Button {
                    model.cancelExport()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Cancel the export")
                .accessibilityLabel("Cancel Export")
            }
            Button {
                model.showsSettings.toggle()
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .accessibilityLabel(model.showsSettings ? "Hide Settings" : "Show Settings")
            .disabled(!model.hasSource)
            Button("Export…") { model.chooseExportDestination() }
                .fixedSize()
                .buttonStyle(.borderedProminent)
                .tint(selectionTint)
                .disabled(!model.hasSource || model.exportProgress != nil)
        }
        .padding(12)
    }

    /// Two pieces of text side by side where the row has room for them, and one over the other where it has not.
    /// Neither piece is ever broken across lines.
    private func twoPart(_ first: String, _ second: String, alignment: HorizontalAlignment) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(second.isEmpty ? first : first + " " + second)
                .fixedSize()
            VStack(alignment: alignment, spacing: 1) {
                Text(first)
                if !second.isEmpty { Text(second) }
            }
            .fixedSize()
        }
        .lineLimit(1)
        .monospacedDigit()
    }

    /// The output's length and its size in pixels, as in "3.00s \u{00B7} 640\u{00D7}360".
    private var outputSummary: String {
        guard let size = model.outputSize else { return "" }
        return String(format: "%.2fs \u{00B7} %d\u{00D7}%d", model.outputDuration?.seconds ?? 0, size.width, size.height)
    }

    /// The scale the preview shows the output at, as a percentage, when the output is what it shows.
    private var previewPercent: Int? {
        guard model.hasSource, model.tool != .crop else { return nil }
        let percent = Int((model.previewScale * 100).rounded())
        return percent == 0 ? nil : percent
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
        if let hint = zoomHint { return hint }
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

/// Makes the window that of a document: the file's name in the title bar, with its icon to drag and the menu of the folders it is in,
/// a mark on the close button while the edit has changes kept nowhere, and a question before closing loses them.
private struct DocumentWindow: ViewModifier {
    let model: AppModel

    func body(content: Content) -> some View {
        named(content)
            .navigationTitle(model.windowTitle)
            .onChange(of: model.hasUnsavedEdits, initial: true) { _, unsaved in
                NSApp.windows.first { $0.isVisible && !($0 is NSPanel) }?.isDocumentEdited = unsaved
            }
            .dismissalConfirmationDialog("Do you want to save the changes to \(model.windowTitle)?", shouldPresent: model.hasUnsavedEdits) {
                Button("Save") { model.saveProject() }
                Button("Don't Save", role: .destructive) { model.discardEdit() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The edit is in no project file and no exported GIF. Your changes will be lost if you don't save them.")
            }
    }

    @ViewBuilder
    private func named(_ content: Content) -> some View {
        if let file = model.documentFile {
            content.navigationDocument(file)
        } else {
            content
        }
    }
}
