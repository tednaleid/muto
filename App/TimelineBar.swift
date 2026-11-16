// ABOUTME: The timeline bar: the segments end to end, the selection and the playhead, drawn with AppKit.
// ABOUTME: Positions and hit testing come from Core's TimelineLayout; this file only draws and forwards the pointer.

import AppKit
import MutoCore
import SwiftUI

enum TimelineTool: Equatable {
    /// Selects segments, drags their edges and moves the playhead.
    case select
    /// Splits the segment that is clicked.
    case blade
}

struct TimelineBar: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> TimelineBarView {
        let view = TimelineBarView()
        view.model = model
        return view
    }

    func updateNSView(_ view: TimelineBarView, context: Context) {
        view.segments = model.segments
        view.selectedSegment = model.selectedSegment
        view.playhead = model.playhead
        view.tool = model.tool
        view.needsDisplay = true
    }
}

final class TimelineBarView: NSView {
    /// What the pointer is dragging, from mouse down to mouse up.
    private enum Drag {
        case playhead
        /// The layout and the edge's time are those at mouse down, so the scale holds still for the whole drag.
        case edge(segment: Int, TimelineLayout.Edge, from: Time, downX: Double, layout: TimelineLayout)
    }

    weak var model: AppModel?
    var segments: [TimeRange] = []
    var selectedSegment: Int?
    var playhead: Time = .zero
    var tool: TimelineTool = .select

    private var drag: Drag?

    private static let inset = 12.0
    private static let gap = 3.0
    private static let grabDistance = 6.0

    override var isFlipped: Bool { true }

    private var layout: TimelineLayout {
        if case .edge(let segment, let edge, _, _, let held) = drag {
            return held.holding(segments, fixing: edge == .start ? .end : .start, ofSegment: segment)
        }
        return TimelineLayout.fitting(segments, width: bounds.width, inset: Self.inset, gap: Self.gap)
    }

    override func draw(_ dirtyRect: NSRect) {
        let track = bounds.insetBy(dx: Self.inset, dy: 8)
        NSColor(white: 0.22, alpha: 1).setFill()
        NSBezierPath(roundedRect: track, xRadius: 6, yRadius: 6).fill()
        guard !segments.isEmpty else { return }

        let layout = self.layout
        for index in segments.indices {
            let span = layout.span(ofSegment: index)
            let rect = NSRect(x: span.lowerBound, y: track.minY, width: max(span.upperBound - span.lowerBound, 1), height: track.height)
            let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
            NSColor.controlAccentColor.withAlphaComponent(index == selectedSegment ? 0.9 : 0.55).setFill()
            path.fill()
            if index == selectedSegment {
                NSColor.white.setStroke()
                path.lineWidth = 2
                path.stroke()
            }
        }

        NSColor.systemRed.setFill()
        NSRect(x: layout.x(for: playhead) - 1, y: 0, width: 2, height: bounds.height).fill()
    }

    override func mouseDown(with event: NSEvent) {
        guard !segments.isEmpty else { return }
        let x = convert(event.locationInWindow, from: nil).x
        let layout = self.layout
        let target = layout.target(atX: x, grabDistance: Self.grabDistance)
        if tool == .blade {
            if target != .outside { model?.perform(.split(layout.time(atX: x))) }
            return
        }
        switch target {
        case .edge(let segment, let edge):
            model?.perform(.selectSegment(segment))
            model?.beginGesture()
            let time = edge == .start ? segments[segment].start : segments[segment].end
            drag = .edge(segment: segment, edge, from: time, downX: x, layout: layout)
        case .body(let segment):
            model?.perform(.selectSegment(segment))
            drag = .playhead
            model?.perform(.setPlayhead(layout.time(atX: x)))
        case .outside:
            model?.perform(.selectSegment(nil))
            drag = .playhead
            model?.perform(.setPlayhead(layout.time(atX: x)))
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let x = convert(event.locationInWindow, from: nil).x
        switch drag {
        case .playhead:
            model?.perform(.setPlayhead(layout.time(atX: x)))
        case .edge(let segment, let edge, let from, let downX, let held):
            let time = held.time(from, movedBy: x - downX)
            model?.perform(edge == .start ? .setSegmentStart(index: segment, time) : .setSegmentEnd(index: segment, time))
            showEdge(edge, ofSegment: segment)
        case nil:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        if case .edge = drag { model?.endGesture() }
        drag = nil
        needsDisplay = true
    }

    /// Puts the playhead on the dragged edge, so the preview shows the frame the edge is on.
    private func showEdge(_ edge: TimelineLayout.Edge, ofSegment index: Int) {
        guard let segment = model?.segments[safe: index] else { return }
        model?.perform(.setPlayhead(edge == .start ? segment.start : segment.end))
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
