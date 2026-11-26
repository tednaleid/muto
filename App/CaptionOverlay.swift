// ABOUTME: The text tool over the preview: an outline around each caption on show, dragged to move it, and a click elsewhere adds one.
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

    /// The caption being dragged and where it was when the drag began.
    private struct Move {
        let index: Int
        let x: Double
        let y: Double
    }

    let model: AppModel
    @State private var move: Move?
    /// The drag in progress began outside every caption.
    @State private var missed = false

    /// Shorter than this, a drag is a click.
    private static let clickDistance = 3.0

    var body: some View {
        GeometryReader { geometry in
            if let output = model.outputSize {
                let shown = fittedRect(of: output, in: geometry.size)
                let boxes = boxes(in: output, shown: shown)
                ZStack {
                    ForEach(boxes) { box in
                        let selected = box.id == model.selectedCaption
                        Rectangle()
                            .strokeBorder(
                                selected ? Color(nsColor: TimelineBarView.selectionColor) : Color.white.opacity(0.6),
                                style: StrokeStyle(lineWidth: selected ? 2 : 1, dash: selected ? [] : [4, 3])
                            )
                            .frame(width: box.rect.width, height: box.rect.height)
                            .position(x: box.rect.midX, y: box.rect.midY)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(drag(over: boxes, shown: shown))
                .pointerStyle(.default)
                .accessibilityLabel("Captions on this frame: \(boxes.count)")
            }
        }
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
                    model.selectCaption(hit.id)
                    model.beginGesture()
                    move = Move(index: hit.id, x: hit.caption.x, y: hit.caption.y)
                }
                guard let move, hypot(value.translation.width, value.translation.height) >= Self.clickDistance else { return }
                model.perform(.setCaptionPosition(
                    model.captionsShareEdits ? .all : .caption(move.index),
                    x: move.x + value.translation.width / shown.width, y: move.y + value.translation.height / shown.height
                ))
            }
            .onEnded { value in
                if move != nil {
                    model.endGesture()
                } else if hypot(value.translation.width, value.translation.height) < Self.clickDistance, shown.contains(value.location) {
                    model.addCaption(x: (value.location.x - shown.minX) / shown.width, y: (value.location.y - shown.minY) / shown.height)
                }
                move = nil
                missed = false
            }
    }
}

/// The selected caption's text, size and colour, in a row under the preview so that it covers no caption.
struct CaptionBar: View {
    let model: AppModel
    @FocusState private var typing: Bool

    private static let colors = [
        ("White", "#FFFFFF"), ("Yellow", "#FFE000"), ("Cyan", "#40E0FF"), ("Green", "#50E060"), ("Pink", "#FF70B0"), ("Red", "#FF4040")
    ]
    private static let sizes = 0.03...0.3

    var body: some View {
        HStack(spacing: 10) {
            if let index = model.selectedCaption, model.captions.indices.contains(index), let scope = model.captionScope {
                // The binding can be read once more after its caption has been deleted.
                let text = Binding(
                    get: { model.captions.indices.contains(index) ? model.captions[index].text : "" },
                    set: { model.perform(.setCaptionText(index: index, $0)) }
                )
                TextField("Caption text", text: text)
                    .textFieldStyle(.roundedBorder)
                    .focused($typing)
                    .onSubmit {
                        typing = false
                        // The field's editor can keep the keyboard after the focus state says otherwise.
                        NSApp.keyWindow?.makeFirstResponder(nil)
                    }
                    .frame(minWidth: 140)
                sizeSlider(of: model.drawnCaptions[index], scope)
                colorPicker(of: model.captions[index], scope)
                Picker("Applies to", selection: Binding(get: { model.captionsShareEdits }, set: { model.captionsShareEdits = $0 })) {
                    Text("This caption").tag(false)
                    Text("All captions").tag(true)
                }
                .labelsHidden()
                .fixedSize()
                Button {
                    model.perform(.deleteSelection)
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Delete Caption")
            } else {
                Text("Click the preview to add a caption at the playhead")
                    .foregroundStyle(.secondary)
                Spacer()
            }
            Button("Done") { model.tool = .select }
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .onChange(of: typing) { _, isTyping in
            model.isTyping = isTyping
            // Everything typed until the field gives up the keyboard is one undo step.
            if isTyping { model.beginGesture() } else { model.endGesture() }
        }
        .onChange(of: model.focusesCaptionText, initial: true) { _, focuses in
            guard focuses else { return }
            model.focusesCaptionText = false
            typing = true
            // The new caption's placeholder text is selected, so that typing replaces it.
            DispatchQueue.main.async { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
        }
        .onDisappear { model.isTyping = false }
    }

    private func sizeSlider(of caption: PlannedCaption, _ scope: CaptionScope) -> some View {
        Slider(
            value: Binding(get: { caption.size }, set: { model.perform(.setCaptionSize(scope, $0)) }), in: Self.sizes
        ) { editing in
            if editing { model.beginGesture() } else { model.endGesture() }
        }
        .frame(width: 90)
        .accessibilityLabel("Text size")
    }

    private func colorPicker(of caption: Caption, _ scope: CaptionScope) -> some View {
        let current = caption.color ?? model.project?.captionStyle.color ?? "#FFFFFF"
        return Picker("Colour", selection: Binding(get: { current.uppercased() }, set: { model.perform(.setCaptionColor(scope, $0)) })) {
            ForEach(Self.colors, id: \.1) { name, hex in
                Text(name).tag(hex)
            }
        }
        .labelsHidden()
        .fixedSize()
    }
}
