// ABOUTME: The timeline bar: a ruler in source time over a filmstrip of the segments, drawn with AppKit.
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
        view.thumbnails = model.source?.thumbnails
        view.aspectRatio = model.source.map { Double($0.renderer.info.pixelSize.width) / Double(max($0.renderer.info.pixelSize.height, 1)) } ?? 1
        view.thumbnails?.onLoad = { [weak view] in view?.needsDisplay = true }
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
    var thumbnails: ThumbnailStore?
    /// Width over height of a source frame.
    var aspectRatio = 1.0

    private var drag: Drag?

    private static let inset = 12.0
    private static let rulerHeight = 16.0
    private static let tickSpacing = 64.0
    private static let gap = 3.0
    private static let grabDistance = 6.0

    override var isFlipped: Bool { true }

    private var layout: TimelineLayout {
        if case .edge(let segment, let edge, _, _, let held) = drag {
            return held.holding(segments, fixing: edge == .start ? .end : .start, ofSegment: segment)
        }
        return TimelineLayout.fitting(segments, width: bounds.width, inset: Self.inset, gap: Self.gap)
    }

    /// The filmstrip's rectangle, below the ruler.
    private var track: NSRect {
        NSRect(x: Self.inset, y: Self.rulerHeight, width: bounds.width - 2 * Self.inset, height: bounds.height - Self.rulerHeight - 4)
    }

    override func draw(_ dirtyRect: NSRect) {
        let track = self.track
        NSColor(white: 0.16, alpha: 1).setFill()
        NSBezierPath(roundedRect: track, xRadius: 6, yRadius: 6).fill()
        guard !segments.isEmpty else { return }

        let layout = self.layout
        drawRuler(layout)
        let tileWidth = track.height * aspectRatio
        let tiles = layout.thumbnailTiles(width: tileWidth, visible: bounds.minX...bounds.maxX)
        let tileDuration = Time(seconds: tileWidth / layout.pointsPerSecond)
        for index in segments.indices {
            let span = layout.span(ofSegment: index)
            let rect = NSRect(x: span.lowerBound, y: track.minY, width: max(span.upperBound - span.lowerBound, 1), height: track.height)
            let path = NSBezierPath(roundedRect: rect, xRadius: 4, yRadius: 4)
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            NSColor(white: 0.3, alpha: 1).setFill()
            rect.fill()
            for tile in tiles where tile.segment == index {
                guard let image = thumbnails?.image(at: tile.time, orWithin: tileDuration) else { continue }
                let tileRect = NSRect(x: tile.x, y: track.minY, width: tileWidth, height: track.height)
                NSImage(cgImage: image, size: tileRect.size)
                    .draw(in: tileRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            NSGraphicsContext.restoreGraphicsState()
            if index == selectedSegment {
                NSColor.controlAccentColor.setStroke()
                let border = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4)
                border.lineWidth = 2
                border.stroke()
            }
        }

        NSColor.systemRed.setFill()
        NSRect(x: layout.x(for: playhead) - 1, y: 0, width: 2, height: bounds.height).fill()
    }

    /// Ticks and labels in source time. A label that would run into the one before it is left out.
    private func drawRuler(_ layout: TimelineLayout) {
        let ticks = layout.rulerTicks(minimumSpacing: Self.tickSpacing)
        let showsFractions = ticks.contains { $0.time.seconds != $0.time.seconds.rounded() }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular),
            .foregroundColor: NSColor.secondaryLabelColor
        ]
        var labelsEnd = -Double.infinity
        for tick in ticks {
            NSColor.tertiaryLabelColor.setFill()
            NSRect(x: tick.x, y: Self.rulerHeight - 5, width: 1, height: 5).fill()
            let minutes = Int(tick.time.seconds) / 60
            let seconds = tick.time.seconds - Double(minutes * 60)
            let label = String(format: showsFractions ? "%d:%04.1f" : "%d:%02.0f", minutes, seconds) as NSString
            guard tick.x + 3 > labelsEnd + 6 else { continue }
            label.draw(at: NSPoint(x: tick.x + 3, y: 1), withAttributes: attributes)
            labelsEnd = tick.x + 3 + label.size(withAttributes: attributes).width
        }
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
