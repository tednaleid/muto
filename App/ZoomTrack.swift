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
        view.needsDisplay = true
        view.window?.invalidateCursorRects(for: view)
    }
}

final class ZoomTrackView: NSView {
    private enum Part {
        case start
        case body
        case end
    }

    /// The region being dragged, the part of it held, and that part's time when the pointer was at `downX`.
    private struct Drag {
        let index: Int
        let part: Part
        let from: Time
        let downX: Double
    }

    weak var model: AppModel?
    var regions: [ZoomRegion] = []
    var selected: Int?
    var segments: [TimeRange] = []
    var duration: Time = .zero
    var playhead: Time = .zero

    private var drag: Drag?

    /// The same as the timeline's, so that a time is at the same place in both.
    private static let inset = 12.0
    /// How near an end of a bar the pointer takes hold of that end.
    private static let endReach = 5.0
    /// The narrowest bar that shows its region's scale.
    private static let narrowestLabelled = 16.0
    private static let barColor = NSColor(srgbRed: 0.16, green: 0.42, blue: 0.62, alpha: 1)

    override var isFlipped: Bool { true }

    private var layout: TimelineLayout {
        TimelineLayout.fitting(segments, duration: duration, width: bounds.width, inset: Self.inset)
    }

    private func bar(of region: ZoomRegion, _ layout: TimelineLayout) -> NSRect {
        let span = layout.span(of: region.range)
        return NSRect(x: span.lowerBound, y: 2, width: max(span.upperBound - span.lowerBound, 3), height: bounds.height - 4)
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(white: 0.16, alpha: 1).setFill()
        NSBezierPath(roundedRect: bounds.insetBy(dx: Self.inset, dy: 0), xRadius: 5, yRadius: 5).fill()
        guard !segments.isEmpty else { return }
        let layout = self.layout
        for (index, region) in regions.enumerated() {
            let bar = bar(of: region, layout).insetBy(dx: 0.5, dy: 0.5)
            let path = NSBezierPath(roundedRect: bar, xRadius: 4, yRadius: 4)
            Self.barColor.setFill()
            path.fill()
            (index == selected ? TimelineBarView.selectionColor : NSColor(white: 0.8, alpha: 1)).setStroke()
            path.lineWidth = index == selected ? 2 : 1
            path.stroke()
            // A bar too narrow for a digit has no label; there is nothing to clip the text to.
            guard bar.width >= Self.narrowestLabelled else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(rect: bar.insetBy(dx: 4, dy: 0)).addClip()
            let label = "\(Int((region.scale * 100).rounded()))%" as NSString
            label.draw(at: NSPoint(x: bar.minX + 5, y: bar.midY - 6.5), withAttributes: [
                .font: NSFont.systemFont(ofSize: 10, weight: .semibold), .foregroundColor: NSColor.white
            ])
            NSGraphicsContext.restoreGraphicsState()
        }
        NSColor.systemRed.setFill()
        NSRect(x: layout.x(for: playhead) - 1, y: 0, width: 2, height: bounds.height).fill()
    }

    private func region(atX x: Double, _ layout: TimelineLayout) -> Int? {
        regions.indices.last { index in
            let bar = bar(of: regions[index], layout)
            return bar.minX <= x && x <= bar.maxX
        }
    }

    private func part(of bar: NSRect, atX x: Double) -> Part {
        guard bar.width > 3 * Self.endReach else { return .body }
        if x - bar.minX <= Self.endReach { return .start }
        return bar.maxX - x <= Self.endReach ? .end : .body
    }

    override func resetCursorRects() {
        let layout = self.layout
        for region in regions {
            let bar = bar(of: region, layout)
            guard bar.width > 3 * Self.endReach else { continue }
            addCursorRect(NSRect(x: bar.minX, y: bar.minY, width: Self.endReach, height: bar.height), cursor: .resizeLeftRight)
            addCursorRect(NSRect(x: bar.maxX - Self.endReach, y: bar.minY, width: Self.endReach, height: bar.height), cursor: .resizeLeftRight)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard !segments.isEmpty else { return }
        let x = convert(event.locationInWindow, from: nil).x
        let layout = self.layout
        guard let index = region(atX: x, layout) else {
            // A double click on the empty track adds a region there.
            if event.clickCount == 2 {
                model?.addZoom(at: layout.time(atX: x))
            } else {
                model?.perform(.selectZoom(nil))
            }
            return
        }
        let part = part(of: bar(of: regions[index], layout), atX: x)
        model?.selectZoom(index)
        model?.beginGesture()
        drag = Drag(index: index, part: part, from: part == .end ? regions[index].range.end : regions[index].range.start, downX: x)
    }

    override func mouseDragged(with event: NSEvent) {
        // A region deleted in the middle of its drag leaves another at its index.
        guard let drag, model?.selectedZoom == drag.index else { return }
        let time = layout.time(drag.from, movedBy: convert(event.locationInWindow, from: nil).x - drag.downX)
        switch drag.part {
        case .start: model?.perform(.setZoomStart(index: drag.index, time))
        case .body: model?.perform(.moveZoom(index: drag.index, time))
        case .end: model?.perform(.setZoomEnd(index: drag.index, time))
        }
    }

    override func mouseUp(with event: NSEvent) {
        if drag != nil { model?.endGesture() }
        drag = nil
        window?.invalidateCursorRects(for: self)
    }
}
