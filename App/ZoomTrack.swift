// ABOUTME: The zoom track over the timeline: a bar for each zoom region, dragged to move it or by an end to change its range.
// ABOUTME: Positions come from Core's TimelineLayout, as the timeline's do, so the bars line up with the filmstrip.

import AppKit
import MutoCore
import SwiftUI

struct ZoomTrack: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> ZoomTrackView {
        let view = ZoomTrackView()
        view.model = model
        return view
    }

    func updateNSView(_ view: ZoomTrackView, context: Context) {
        view.regions = model.zoomRegions
        view.selected = model.selectedZoom
        view.segments = model.segments
        view.duration = model.duration
        view.playhead = model.playhead
        view.magnified = model.magnifier.magnified
        view.needsDisplay = true
        view.window?.invalidateCursorRects(for: view)
    }
}

final class ZoomTrackView: NSView {
    weak var model: AppModel?
    var regions: [ZoomRegion] = []
    var selected: Int?
    var segments: [TimeRange] = []
    var duration: Time = .zero
    var playhead: Time = .zero
    /// Given so that the view is drawn again when it changes; the layout is always the magnifier's.
    var magnified: TimelineLayout?

    private var drag: BarDrag?

    /// The narrowest bar that shows its region's scale.
    private static let narrowestLabeled = 16.0
    private static let barColor = NSColor(srgbRed: 0.16, green: 0.42, blue: 0.62, alpha: 1)

    override var isFlipped: Bool { true }

    private var layout: TimelineLayout {
        model?.magnifier.layout(segments, duration: duration, width: bounds.width)
            ?? .fitting(segments, duration: duration, width: bounds.width, inset: TimelineMagnifier.inset)
    }

    private var bars: TrackBars { TrackBars(regions.map(\.range), layout: layout) }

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
        for (index, region) in regions.enumerated() {
            let bar = rect(of: bars.span(of: index)).insetBy(dx: 0.5, dy: 0.5)
            let path = NSBezierPath(roundedRect: bar, xRadius: 4, yRadius: 4)
            Self.barColor.setFill()
            path.fill()
            (index == selected ? TimelineBarView.selectionColor : NSColor(white: 0.8, alpha: 1)).setStroke()
            path.lineWidth = index == selected ? 2 : 1
            path.stroke()
            // A bar too narrow for a digit has no label; there is nothing to clip the text to.
            guard bar.width >= Self.narrowestLabeled else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: bar.insetBy(dx: 4, dy: 0)).addClip()
            let label = "\(Int((region.scale * 100).rounded()))%" as NSString
            label.draw(at: NSPoint(x: bar.minX + 5, y: bar.midY - 6.5), withAttributes: [
                .font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: NSColor.white
            ])
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        drawPlayhead(playhead, layout)
    }

    override func resetCursorRects() {
        let bars = self.bars
        for index in regions.indices {
            for edge in [TimelineLayout.Edge.start, .end] {
                addCursorRect(rect(of: bars.grabber(of: index, edge, width: BarDrag.endReach)), cursor: .resizeLeftRight)
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !segments.isEmpty else { return }
        let x = convert(event.locationInWindow, from: nil).x
        guard let target = bars.target(atX: x, selected: selected, grabDistance: BarDrag.endReach) else {
            // A double click on the empty track adds a region there.
            if event.clickCount == 2 {
                model?.addZoom(at: layout.time(atX: x))
            } else {
                model?.perform(.selectZoom(nil))
            }
            return
        }
        let index = target.index
        model?.selectZoom(index)
        model?.beginGesture()
        drag = BarDrag(target, of: regions[index].range, atX: x)
        magnifyAfterPause()
    }

    override func mouseDragged(with event: NSEvent) {
        // A region deleted in the middle of its drag leaves another at its index.
        guard let index = drag?.target.index, model?.selectedZoom == index,
              let time = drag?.move(toX: convert(event.locationInWindow, from: nil).x, in: layout) else { return }
        switch drag?.target.part {
        case .edge(.start): model?.perform(.setZoomStart(index: index, time))
        case .edge(.end): model?.perform(.setZoomEnd(index: index, time))
        case .body: model?.perform(.moveZoom(index: index, time))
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
            guard model.selectedZoom == target.index, model.zoomRegions.indices.contains(target.index) else { return nil }
            return BarDrag.time(of: target.part, in: model.zoomRegions[target.index].range)
        } then: { [weak self] time in
            self?.drag?.restart(at: time)
        }
    }
}
