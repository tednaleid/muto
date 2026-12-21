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
        view.magnified = model.magnifier.magnified
        view.needsDisplay = true
        view.window?.invalidateCursorRects(for: view)
    }
}

final class CaptionTrackView: NSView {
    weak var model: AppModel?
    var captions: [Caption] = []
    /// The color each caption's text is drawn in on the output.
    var colors: [CaptionColor] = []
    var selected: Int?
    var allSelected: Set<Int> = []
    var segments: [TimeRange] = []
    var duration: Time = .zero
    var playhead: Time = .zero
    /// Given so that the view is drawn again when it changes; the layout is always the magnifier's.
    var magnified: TimelineLayout?

    private var drag: BarDrag?

    /// The narrowest bar that shows its caption's text.
    private static let narrowestLabeled = 16.0

    override var isFlipped: Bool { true }

    private var layout: TimelineLayout {
        model?.magnifier.layout(segments, duration: duration, width: bounds.width)
            ?? .fitting(segments, duration: duration, width: bounds.width, inset: TimelineMagnifier.inset)
    }

    private var bars: TrackBars { TrackBars(captions.map(\.range), layout: layout) }

    private func rect(of span: ClosedRange<Double>) -> NSRect {
        NSRect(x: span.lowerBound, y: 2, width: span.upperBound - span.lowerBound, height: bounds.height - 4)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.16, alpha: 1).setFill()
        let track = NSBezierPath(roundedRect: bounds.insetBy(dx: TimelineMagnifier.inset, dy: 0), xRadius: 5, yRadius: 5)
        track.fill()
        guard !segments.isEmpty else { return }
        let (layout, bars) = (self.layout, self.bars)
        NSGraphicsContext.saveGraphicsState()
        // A magnified bar can reach past the track.
        if magnified != nil { track.addClip() }
        for (index, caption) in captions.enumerated() {
            // A bar is in its caption's colors: the text's color on its outline's, edged with the color that stands out from that.
            let color = colors.indices.contains(index) ? colors[index] : .white
            let isSelected = allSelected.contains(index)
            let bar = rect(of: bars.span(of: index)).insetBy(dx: 0.5, dy: 0.5)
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
            guard bar.width >= Self.narrowestLabeled else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: bar.insetBy(dx: 4, dy: 0)).addClip()
            let label = caption.text.replacingOccurrences(of: "\n", with: " ") as NSString
            label.draw(at: NSPoint(x: bar.minX + 5, y: bar.midY - 6.5), withAttributes: attributes)
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        drawPlayhead(playhead, layout)
    }

    private static func color(_ color: CaptionColor) -> NSColor {
        NSColor(srgbRed: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255, alpha: 1)
    }

    override func resetCursorRects() {
        let bars = self.bars
        for index in captions.indices {
            for edge in [TimelineLayout.Edge.start, .end] {
                addCursorRect(rect(of: bars.grabber(of: index, edge, width: BarDrag.endReach)), cursor: .resizeLeftRight)
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !segments.isEmpty else { return }
        let x = convert(event.locationInWindow, from: nil).x
        guard let target = bars.target(atX: x, selected: selected, grabDistance: BarDrag.endReach) else {
            // A double click on the empty track adds a caption there.
            if event.clickCount == 2 {
                model?.addCaption(at: layout.time(atX: x))
            } else {
                model?.perform(.selectCaption(nil))
            }
            return
        }
        let index = target.index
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
        model?.selectCaption(index)
        model?.beginGesture()
        drag = BarDrag(target, of: captions[index].range, atX: x)
        magnifyAfterPause()
    }

    override func mouseDragged(with event: NSEvent) {
        // A caption deleted in the middle of its drag leaves another at its index.
        guard let index = drag?.target.index, model?.selectedCaption == index,
              let time = drag?.move(toX: convert(event.locationInWindow, from: nil).x, in: layout) else { return }
        switch drag?.target.part {
        case .edge(.start): model?.perform(.setCaptionStart(index: index, time))
        case .edge(.end): model?.perform(.setCaptionEnd(index: index, time))
        case .body: model?.perform(.moveCaption(index: index, time))
        case nil: break
        }
        magnifyAfterPause()
    }

    override func mouseUp(with event: NSEvent) {
        model?.magnifier.dragEnded()
        if drag != nil { model?.endGesture() }
        drag = nil
        window?.invalidateCursorRects(for: self)
    }

    /// Magnifies the tracks and the timeline around the end that is dragged once the pointer has held still.
    private func magnifyAfterPause() {
        guard let model, let target = drag?.target, target.part != .body else { return }
        model.magnifier.magnifyAfterPause(frameRate: model.sourceFrameRate) { [unowned self] in
            layout
        } edge: {
            guard model.selectedCaption == target.index, model.captions.indices.contains(target.index) else { return nil }
            return BarDrag.time(of: target.part, in: model.captions[target.index].range)
        } then: { [weak self] time in
            self?.drag?.restart(at: time)
        }
    }
}
