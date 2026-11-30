// ABOUTME: The text tool over the preview: a frame around the selected caption, a drag to move one, a click to type in one or add one.
// ABOUTME: Where a caption is drawn comes from the adapter that draws it; the edits are the editor's.

import MutoAdapters
import MutoCore
import SwiftUI

struct CaptionOverlay: View {
    /// A caption on show and where its text is drawn in the preview.
    private struct Box: Identifiable {
        let id: Int
        let caption: PlannedCaption
        let rect: CGRect
    }

    /// The caption being dragged, where it was when the drag began, and the captions that go where it goes.
    private struct Move {
        let index: Int
        let x: Double
        let y: Double
        let scope: CaptionScope
    }

    let model: AppModel
    @State private var move: Move?
    /// The drag in progress began outside every caption.
    @State private var missed = false
    /// Where the pointer is, which chooses its shape.
    @State private var pointer: CGPoint?

    /// Shorter than this, a drag is a click.
    private static let clickDistance = 3.0

    var body: some View {
        GeometryReader { geometry in
            if let output = model.outputSize {
                let shown = model.previewRect(of: output, in: geometry.size)
                let boxes = boxes(in: output, shown: shown)
                ZStack {
                    // Only selected captions are framed, so the others look as they will in the output.
                    ForEach(boxes.filter { model.selectedCaptions.contains($0.id) }) { box in
                        Rectangle()
                            .strokeBorder(Color(nsColor: TimelineBarView.selectionColor), lineWidth: 2)
                            .frame(width: box.rect.width, height: box.rect.height)
                            .position(x: box.rect.midX, y: box.rect.midY)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(drag(over: boxes, shown: shown))
                .simultaneousGesture(SpatialTapGesture(count: 2).onEnded { tap in
                    if let hit = boxes.last(where: { $0.rect.contains(tap.location) }) {
                        model.editCaptionText(hit.id, .selectingAll)
                    }
                })
                .onContinuousHover { phase in
                    if case .active(let point) = phase { pointer = point } else { pointer = nil }
                }
                .pointerStyle(pointerStyle(over: boxes, shown: shown))
                .accessibilityLabel("Captions on this frame: \(boxes.count)")
            }
        }
    }

    /// A hand over a caption, which a drag moves, and a text pointer over the rest of the frame, where a click adds a caption.
    private func pointerStyle(over boxes: [Box], shown: CGRect) -> PointerStyle? {
        guard let pointer else { return nil }
        if move != nil { return .grabActive }
        if boxes.contains(where: { $0.rect.contains(pointer) }) { return .grabIdle }
        return shown.contains(pointer) ? .horizontalText : nil
    }

    /// The captions drawn at the playhead, each with its box in the preview's points.
    private func boxes(in output: PixelSize, shown: CGRect) -> [Box] {
        let scale = shown.width / Double(max(output.width, 1))
        return model.drawnCaptions.enumerated().compactMap { index, caption in
            guard caption.range.contains(model.playhead) else { return nil }
            let box = captionBox(of: caption, in: output)
            return Box(id: index, caption: caption, rect: CGRect(
                x: shown.minX + Double(box.x) * scale, y: shown.minY + Double(box.y) * scale,
                width: Double(box.width) * scale, height: Double(box.height) * scale
            ).insetBy(dx: -3, dy: -3))
        }
    }

    private func drag(over boxes: [Box], shown: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if move == nil, !missed {
                    // The caption drawn last is on top.
                    guard let hit = boxes.last(where: { $0.rect.contains(value.startLocation) }) else {
                        missed = true
                        return
                    }
                    // One of several selected captions takes the rest with it, so that all can be put in one place.
                    let together = model.selectedCaptions.count > 1 && model.selectedCaptions.contains(hit.id)
                    if !together { model.selectCaption(hit.id) }
                    model.beginGesture()
                    move = Move(index: hit.id, x: hit.caption.x, y: hit.caption.y, scope: together ? .selected : .caption(hit.id))
                }
                // A caption deleted in the middle of its drag leaves another at its index.
                guard let move, model.selectedCaptions.contains(move.index),
                      hypot(value.translation.width, value.translation.height) >= Self.clickDistance else { return }
                model.perform(.setCaptionPosition(
                    move.scope,
                    x: move.x + value.translation.width / shown.width, y: move.y + value.translation.height / shown.height
                ))
            }
            .onEnded { value in
                if let move {
                    model.endGesture()
                    // A click on a caption, without a drag, is for typing in it.
                    if hypot(value.translation.width, value.translation.height) < Self.clickDistance {
                        model.editCaptionText(move.index, .atEnd)
                    }
                } else if hypot(value.translation.width, value.translation.height) < Self.clickDistance, shown.contains(value.location) {
                    model.addCaption(x: (value.location.x - shown.minX) / shown.width, y: (value.location.y - shown.minY) / shown.height)
                }
                move = nil
                missed = false
            }
    }
}

/// The selected caption's text, size and color, in a row under the preview so that it covers no caption.
struct CaptionBar: View {
    let model: AppModel
    @FocusState private var typing: Bool
    /// Runs while colors are being tried in the color panel, and ends their undo step when the trying pauses.
    @State private var choosing: Task<Void, Never>?

    static let colors = [
        ("White", "#FFFFFF"), ("Black", "#000000"), ("Yellow", "#FFE000"), ("Cyan", "#40E0FF"), ("Green", "#50E060"),
        ("Pink", "#FF70B0"), ("Red", "#FF4040")
    ]
    /// How long the color panel is left alone before the colors tried in it become one undo step.
    private static let choosingPause = Duration.milliseconds(600)
    static let sizes = 0.03...0.3
    /// How long the row is given to be laid out in the window.
    private static let settleTime = Duration.milliseconds(60)

    var body: some View {
        HStack(spacing: 10) {
            let index = model.selectedCaption.flatMap { model.captions.indices.contains($0) ? $0 : nil }
            // With no caption selected the controls show the caption style and do nothing.
            let shown = index.map { model.drawnCaptions[$0] } ?? styleCaption
            Group {
                // The binding can be read once more after its caption has been deleted.
                let text = Binding(
                    get: { index.flatMap { model.captions.indices.contains($0) ? model.captions[$0].text : nil } ?? "" },
                    set: { text in index.map { model.perform(.setCaptionText(index: $0, text)) } }
                )
                TextField(index == nil ? "No caption selected" : "Caption text", text: text)
                    .textFieldStyle(.roundedBorder)
                    .focused($typing)
                    .onSubmit {
                        typing = false
                        // The field's editor can keep the keyboard after the focus state says otherwise.
                        NSApp.keyWindow?.makeFirstResponder(nil)
                    }
                    .frame(minWidth: 140)
                sizeSlider(of: shown)
                colorMenu(of: shown)
                colorWell(of: shown)
                Button {
                    model.perform(.deleteSelection)
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel(model.deleteLabel)
            }
            .disabled(index == nil)
            Button("Done") { model.tool = .select }
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        // The window makes room for the row by this height.
        .frame(height: AppModel.captionRowHeight)
        .onChange(of: typing) { _, isTyping in
            model.setTyping(isTyping, in: .captionRow)
            // Everything typed until the field gives up the keyboard is one undo step.
            if isTyping { model.beginGesture() } else { model.endGesture() }
        }
        .onChange(of: model.captionTextFocus, initial: true) { _, focus in
            guard let focus else { return }
            model.captionTextFocus = nil
            // The row may have only now been put in the window. A field asked to take the keyboard before it is there
            // reports that it has it and receives nothing, so the asking waits; the field's editor is in place a moment later again.
            Task {
                try? await Task.sleep(for: Self.settleTime)
                // The text typed is one caption's, so a selection that has grown since the asking is left alone.
                guard model.selectedCaptions.count == 1 else { return }
                typing = true
                try? await Task.sleep(for: Self.settleTime)
                let action = focus == .selectingAll ? #selector(NSText.selectAll(_:)) : #selector(NSResponder.moveToEndOfDocument(_:))
                NSApp.sendAction(action, to: nil, from: nil)
            }
        }
        .onChange(of: model.selectedCaptions.count) { _, count in
            if count > 1 { typing = false }
        }
        .onDisappear { model.setTyping(false, in: .captionRow) }
    }

    /// A caption with the caption style's size and color, for the controls to show while no caption is selected.
    private var styleCaption: PlannedCaption {
        let style = model.project?.captionStyle ?? CaptionStyle()
        return PlannedCaption(
            text: "", range: TimeRange(start: .zero, end: .zero), x: style.x, y: style.y, size: style.size,
            color: CaptionColor(hex: style.color) ?? .white
        )
    }

    /// The size and color are set for every selected caption; they are shown for the one selected last.
    private func sizeSlider(of caption: PlannedCaption) -> some View {
        HStack(spacing: 6) {
            Slider(
                value: Binding(get: { caption.size }, set: { model.perform(.setCaptionSize(.selected, $0)) }), in: Self.sizes
            ) { editing in
                if editing { model.beginGesture() } else { model.endGesture() }
            }
            .frame(width: 90)
            .accessibilityLabel("Text size")
            // A size is a share of the frame's height, which the output's size makes a number of pixels.
            if let height = model.outputSize?.height {
                Text("\(Int((caption.size * Double(height)).rounded())) px")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .frame(width: 42, alignment: .leading)
                    .help("The height of the text in the output")
            }
        }
    }

    private func colorMenu(of caption: PlannedCaption) -> some View {
        let current = hex(caption.color)
        return Picker("Color", selection: Binding(get: { current }, set: { model.perform(.setCaptionColor(.selected, $0)) })) {
            ForEach(Self.colors, id: \.1) { name, hex in
                Text(name).tag(hex)
            }
            if !Self.colors.contains(where: { $0.1 == current }) {
                Text("Custom").tag(current)
            }
        }
        .labelsHidden()
        .fixedSize()
    }

    /// Opens the system's color panel. The colors tried while it is dragged are one undo step.
    private func colorWell(of caption: PlannedCaption) -> some View {
        let shown = Color(
            .sRGB, red: Double(caption.color.red) / 255, green: Double(caption.color.green) / 255, blue: Double(caption.color.blue) / 255
        )
        return ColorPicker("Any color", selection: Binding(get: { shown }, set: { pick($0) }), supportsOpacity: false)
            .labelsHidden()
    }

    private func pick(_ color: Color) {
        guard let picked = NSColor(color).usingColorSpace(.sRGB) else { return }
        if choosing == nil { model.beginGesture() }
        choosing?.cancel()
        model.perform(.setCaptionColor(.selected, hex(CaptionColor(
            red: UInt8((picked.redComponent * 255).rounded()), green: UInt8((picked.greenComponent * 255).rounded()),
            blue: UInt8((picked.blueComponent * 255).rounded())
        ))))
        choosing = Task {
            try? await Task.sleep(for: Self.choosingPause)
            guard !Task.isCancelled else { return }
            model.endGesture()
            choosing = nil
        }
    }

    private func hex(_ color: CaptionColor) -> String {
        String(format: "#%02X%02X%02X", color.red, color.green, color.blue)
    }
}
