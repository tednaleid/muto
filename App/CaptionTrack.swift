// ABOUTME: The caption track over the timeline: a bar for each caption, dragged to move it or by an end to change its range.
// ABOUTME: Positions come from Core's TimelineLayout, as the timeline's do, so the bars line up with the filmstrip.

import AppKit
import MutoCore
import SwiftUI

struct CaptionTrack: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> CaptionTrackView {
        let view = CaptionTrackView()
        view.model = model
        return view
    }

    func updateNSView(_ view: CaptionTrackView, context: Context) {
        view.captions = model.captions
        view.colors = model.drawnCaptions.map(\.color)
        view.selected = model.selectedCaption
        view.allSelected = model.selectedCaptions
        view.segments = model.segments
        view.duration = model.duration
        view.playhead = model.playhead
        view.needsDisplay = true
        view.window?.invalidateCursorRects(for: view)
    }
}

final class CaptionTrackView: NSView {
    private enum Part {
        case start
        case body
        case end
    }

    /// The caption being dragged, the part of it held, and that part's time when the pointer was at `downX`.
    private struct Drag {
        let index: Int
        let part: Part
        let from: Time
        let downX: Double
    }

    weak var model: AppModel?
    var captions: [Caption] = []
    /// The colour each caption's text is drawn in on the output.
    var colors: [CaptionColor] = []
    var selected: Int?
    var allSelected: Set<Int> = []
    var segments: [TimeRange] = []
    var duration: Time = .zero
    var playhead: Time = .zero

    private var drag: Drag?

    /// The same as the timeline's, so that a time is at the same place in both.
    private static let inset = 12.0
    /// How near an end of a bar the pointer takes hold of that end.
    private static let endReach = 5.0
    /// The narrowest bar that shows its caption's text.
    private static let narrowestLabelled = 16.0

    override var isFlipped: Bool { true }

    private var layout: TimelineLayout {
        TimelineLayout.fitting(segments, duration: duration, width: bounds.width, inset: Self.inset)
    }

    private func bar(of caption: Caption, _ layout: TimelineLayout) -> NSRect {
        let span = layout.span(of: caption.range)
        return NSRect(x: span.lowerBound, y: 2, width: max(span.upperBound - span.lowerBound, 3), height: bounds.height - 4)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.16, alpha: 1).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: Self.inset, dy: 0), xRadius: 5, yRadius: 5).fill()
        guard !segments.isEmpty else { return }
        let layout = self.layout
        for (index, caption) in captions.enumerated() {
            // A bar is in its caption's colours: the text's colour on its outline's, edged with the colour that stands out from that.
            let color = colors.indices.contains(index) ? colors[index] : .white
            let isSelected = allSelected.contains(index)
            let bar = bar(of: caption, layout).insetBy(dx: 0.5, dy: 0.5)
            let path = NSBezierPath(roundedRect: bar, xRadius: 4, yRadius: 4)
            Self.color(color.outline).setFill()
            path.fill()
            (isSelected ? TimelineBarView.selectionColor : Self.color(color.outline.outline)).setStroke()
            path.lineWidth = isSelected ? 2 : 1
            path.stroke()
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: Self.color(color)
            ]
            // A bar too narrow for a letter has no label; there is nothing to clip the text to.
            guard bar.width >= Self.narrowestLabelled else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: bar.insetBy(dx: 4, dy: 0)).addClip()
            let label = caption.text.replacingOccurrences(of: "\n", with: " ") as NSString
            label.draw(at: NSPoint(x: bar.minX + 5, y: bar.midY - 6.5), withAttributes: attributes)
            NSGraphicsContext.restoreGraphicsState()
        }
        NSColor.systemRed.setFill()
        NSRect(x: layout.x(for: playhead) - 1, y: 0, width: 2, height: bounds.height).fill()
    }

    private static func color(_ color: CaptionColor) -> NSColor {
        NSColor(srgbRed: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255, alpha: 1)
    }

    /// The topmost caption under `x`, with the selected one first so that it can be held where others overlap it.
    private func caption(atX x: Double, _ layout: TimelineLayout) -> Int? {
        func holds(_ index: Int) -> Bool {
            let bar = bar(of: captions[index], layout)
            return bar.minX <= x && x <= bar.maxX
        }
        if let selected, captions.indices.contains(selected), holds(selected) { return selected }
        return captions.indices.last(where: holds)
    }

    private func part(of bar: NSRect, atX x: Double) -> Part {
        guard bar.width > 3 * Self.endReach else { return .body }
        if x - bar.minX <= Self.endReach { return .start }
        return bar.maxX - x <= Self.endReach ? .end : .body
    }

    override func resetCursorRects() {
        let layout = self.layout
        for caption in captions {
            let bar = bar(of: caption, layout)
            guard bar.width > 3 * Self.endReach else { continue }
            addCursorRect(NSRect(x: bar.minX, y: bar.minY, width: Self.endReach, height: bar.height), cursor: .resizeLeftRight)
            addCursorRect(NSRect(x: bar.maxX - Self.endReach, y: bar.minY, width: Self.endReach, height: bar.height), cursor: .resizeLeftRight)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !segments.isEmpty else { return }
        let x = convert(event.locationInWindow, from: nil).x
        let layout = self.layout
        guard let index = caption(atX: x, layout) else {
            // A double click on the empty track adds a caption there.
            if event.clickCount == 2 {
                model?.addCaption(at: layout.time(atX: x))
            } else {
                model?.perform(.selectCaption(nil))
            }
            return
        }
        if event.modifierFlags.contains(.command) {
            model?.toggleCaptionSelection(index)
            return
        }
        // A double click on a bar is for typing its text, and a third click selects every caption, as it selects the line in text.
        if event.clickCount == 2 {
            model?.editCaptionText(index, .selectingAll)
            return
        }
        if event.clickCount >= 3 {
            model?.selectAllCaptions()
            return
        }
        let part = part(of: bar(of: captions[index], layout), atX: x)
        model?.selectCaption(index)
        model?.beginGesture()
        drag = Drag(index: index, part: part, from: part == .end ? captions[index].range.end : captions[index].range.start, downX: x)
    }

    override func mouseDragged(with event: NSEvent) {
        // A caption deleted in the middle of its drag leaves another at its index.
        guard let drag, model?.selectedCaption == drag.index else { return }
        let time = layout.time(drag.from, movedBy: convert(event.locationInWindow, from: nil).x - drag.downX)
        switch drag.part {
        case .start: model?.perform(.setCaptionStart(index: drag.index, time))
        case .body: model?.perform(.moveCaption(index: drag.index, time))
        case .end: model?.perform(.setCaptionEnd(index: drag.index, time))
        }
    }

    override func mouseUp(with event: NSEvent) {
        if drag != nil { model?.endGesture() }
        drag = nil
        window?.invalidateCursorRects(for: self)
    }
}
