// ABOUTME: The timeline bar: a ruler over a filmstrip of the whole source, with framed segments and dimmed cuts.
// ABOUTME: Positions and hit testing come from Core's TimelineLayout; this file only draws and forwards the pointer.

import AppKit
import MutoCore
import SwiftUI

enum EditTool: Equatable, CaseIterable {
    /// Selects segments, drags their edges and moves the playhead.
    case select
    /// Splits the segment that is clicked.
    case blade
    /// Draws the crop rectangle over the preview. The timeline behaves as it does for select.
    case crop
    /// Adds captions and moves them over the preview. The timeline behaves as it does for select.
    case text
    /// Adds zoom regions and moves their viewports over the preview. The timeline behaves as it does for select.
    case zoom
}

extension EditTool {
    /// The tool's name in the Tools menu.
    var menuTitle: String {
        switch self {
        case .select: "Select"
        case .blade: "Blade"
        case .crop: "Crop"
        case .text: "Text"
        case .zoom: "Zoom"
        }
    }

    /// The key that chooses the tool, pressed alone.
    var key: KeyEquivalent {
        switch self {
        case .select: "a"
        case .blade: "b"
        case .crop: "c"
        case .text: "t"
        case .zoom: "z"
        }
    }
}

struct TimelineBar: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> TimelineBarView {
        let view = TimelineBarView()
        view.model = model
        return view
    }

    func updateNSView(_ view: TimelineBarView, context: Context) {
        let info = model.source?.renderer.info
        view.segments = model.segments
        view.duration = model.duration
        view.selectedSegment = model.selectedSegment
        view.selectedCut = model.selectedCut
        view.playhead = model.playhead
        view.tool = model.tool
        view.thumbnails = model.source?.thumbnails
        view.aspectRatio = info.map { Double($0.pixelSize.width) / Double(max($0.pixelSize.height, 1)) } ?? 1
        view.frameRate = info.map { $0.nominalFrameRate > 0 ? $0.nominalFrameRate : 25 } ?? 25
        view.thumbnails?.onLoad = { [weak view] in view?.needsDisplay = true }
        view.needsDisplay = true
        view.window?.invalidateCursorRects(for: view)
    }
}

final class TimelineBarView: NSView {
    /// What the pointer is dragging, from mouse down to mouse up.
    private enum Drag {
        case playhead
        /// `from` is the edge's time when the pointer was at `downX`.
        case edge(segment: Int, TimelineLayout.Edge, from: Time, downX: Double)
    }

    weak var model: AppModel?
    var segments: [TimeRange] = []
    var duration: Time = .zero
    var selectedSegment: Int?
    var selectedCut: Int?
    var playhead: Time = .zero
    var tool: EditTool = .select
    var thumbnails: ThumbnailStore?
    /// Width over height of a source frame.
    var aspectRatio = 1.0
    /// Source frames per second.
    var frameRate = 25.0

    private var drag: Drag?
    private var lastDragX = 0.0
    /// The magnified layout shown while an edge drag has paused. Its segments are those at the time of the pause.
    private var magnified: TimelineLayout?

    private static let inset = 12.0
    private static let rulerHeight = 16.0
    private static let tickSpacing = 64.0
    private static let grabberWidth = 9.0
    private static let frameWidth = 2.5
    /// The frame of the selected segment or cut.
    static let selectionColor = NSColor(srgbRed: 1, green: 0.84, blue: 0.04, alpha: 1)
    private static let pauseBeforeMagnifying = 0.5
    /// The width of one source frame in the magnified timeline.
    private static let magnifiedFrameWidth = 8.0

    override var isFlipped: Bool { true }

    private var layout: TimelineLayout {
        if var magnified {
            magnified.segments = segments
            return magnified
        }
        return TimelineLayout.fitting(segments, duration: duration, width: bounds.width, inset: Self.inset)
    }

    /// The filmstrip's rectangle, below the ruler.
    private var track: NSRect {
        NSRect(x: Self.inset, y: Self.rulerHeight, width: bounds.width - 2 * Self.inset, height: bounds.height - Self.rulerHeight - 4)
    }

    private func rect(of span: ClosedRange<Double>) -> NSRect {
        NSRect(x: span.lowerBound, y: track.minY, width: span.upperBound - span.lowerBound, height: track.height)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        let track = self.track
        NSColor(white: 0.16, alpha: 1).setFill()
        NSBezierPath(roundedRect: track, xRadius: 6, yRadius: 6).fill()
        guard !segments.isEmpty else { return }

        let layout = self.layout
        drawRuler(layout)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: track).addClip()
        let source = rect(of: layout.span(of: TimeRange(start: .zero, end: duration)))
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(roundedRect: source, xRadius: 4, yRadius: 4).addClip()
        drawThumbnails(layout)
        drawCuts(layout)
        NSGraphicsContext.restoreGraphicsState()
        for index in segments.indices {
            drawFrame(aroundSegment: index, layout)
        }
        NSGraphicsContext.restoreGraphicsState()

        NSColor.systemRed.setFill()
        NSRect(x: layout.x(for: playhead) - 1, y: 0, width: 2, height: bounds.height).fill()
    }

    private func drawThumbnails(_ layout: TimelineLayout) {
        let tileWidth = track.height * aspectRatio
        let tileDuration = Time(seconds: tileWidth / layout.pointsPerSecond)
        NSColor(white: 0.3, alpha: 1).setFill()
        track.fill()
        for tile in layout.thumbnailTiles(width: tileWidth, visible: track.minX...track.maxX) {
            guard let image = thumbnails?.image(at: tile.time, orWithin: tileDuration) else { continue }
            let tileRect = NSRect(x: tile.x, y: track.minY, width: tileWidth, height: track.height)
            NSImage(cgImage: image, size: tileRect.size)
                .draw(in: tileRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
    }

    /// Cuts keep their thumbnails, without colour and darkened, so what could be restored stays visible.
    private func drawCuts(_ layout: TimelineLayout) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        for (index, cut) in layout.cuts.enumerated() {
            let rect = rect(of: layout.span(of: cut))
            context.setBlendMode(.saturation)
            context.setFillColor(gray: 0.5, alpha: 1)
            context.fill(rect)
            context.setBlendMode(.normal)
            context.setFillColor(gray: 0, alpha: 0.6)
            context.fill(rect)
            if index == selectedCut {
                Self.selectionColor.setStroke()
                let border = NSBezierPath(rect: rect.insetBy(dx: 1, dy: 1))
                border.lineWidth = 2
                border.stroke()
            }
        }
    }

    /// A frame around a segment with a grabber at each end: grey, or the selection colour when selected.
    private func drawFrame(aroundSegment index: Int, _ layout: TimelineLayout) {
        // A narrow segment's grabbers can lie outside it, so the frame runs from grabber to grabber.
        let start = layout.grabber(ofSegment: index, .start, width: Self.grabberWidth)
        let end = layout.grabber(ofSegment: index, .end, width: Self.grabberWidth)
        let outer = rect(of: start.lowerBound...max(end.upperBound, start.lowerBound + 2))
        let opening = rect(of: start.upperBound...max(end.lowerBound, start.upperBound)).insetBy(dx: 0, dy: Self.frameWidth)
        let frame = NSBezierPath(roundedRect: outer, xRadius: 4, yRadius: 4)
        frame.append(NSBezierPath(roundedRect: opening, xRadius: 2, yRadius: 2))
        frame.windingRule = .evenOdd
        (index == selectedSegment ? Self.selectionColor : NSColor(white: 0.72, alpha: 1)).setFill()
        frame.fill()
        NSColor(white: 0, alpha: 0.55).setFill()
        for grabber in [start, end] where grabber.upperBound - grabber.lowerBound >= 6 {
            let x = (grabber.lowerBound + grabber.upperBound) / 2
            NSBezierPath(roundedRect: NSRect(x: x - 1, y: outer.midY - 7, width: 2, height: 14), xRadius: 1, yRadius: 1).fill()
        }
    }

    /// Ticks and labels in source time. A label that would run into the one before it is left out.
    private func drawRuler(_ layout: TimelineLayout) {
        let ticks = layout.rulerTicks(minimumSpacing: Self.tickSpacing, visible: track.minX...track.maxX)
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

    override func resetCursorRects() {
        guard tool != .blade else {
            addCursorRect(track, cursor: .crosshair)
            return
        }
        let layout = self.layout
        for index in segments.indices {
            for edge in [TimelineLayout.Edge.start, .end] {
                addCursorRect(rect(of: layout.grabber(ofSegment: index, edge, width: Self.grabberWidth)), cursor: .resizeLeftRight)
            }
        }
    }

    // MARK: Pointer

    override func mouseDown(with event: NSEvent) {
        guard !segments.isEmpty else { return }
        let x = convert(event.locationInWindow, from: nil).x
        let layout = self.layout
        let target = layout.target(atX: x, grabDistance: Self.grabberWidth)
        if tool == .blade {
            guard target != .outside else { return }
            model?.perform(.split(layout.time(atX: x)))
            // One split is the usual need; holding Command keeps the blade for another.
            if !event.modifierFlags.contains(.command) { model?.tool = .select }
            return
        }
        if event.clickCount == 2 {
            restore(target)
            return
        }
        switch target {
        case .edge(let segment, let edge):
            model?.perform(.selectSegment(segment))
            model?.beginGesture()
            drag = .edge(segment: segment, edge, from: edge == .start ? segments[segment].start : segments[segment].end, downX: x)
            lastDragX = x
            magnifyAfterPause()
        case .body(let segment):
            model?.perform(.selectSegment(segment))
            drag = .playhead
            model?.perform(.setPlayhead(layout.time(atX: x)))
        case .cut(let cut):
            model?.perform(.selectCut(cut))
            drag = .playhead
            model?.perform(.setPlayhead(layout.time(atX: x)))
        case .outside:
            model?.perform(.selectSegment(nil))
            drag = .playhead
            model?.perform(.setPlayhead(layout.time(atX: x)))
        }
    }

    /// A double click restores a cut, or removes the split or cut that an edge borders.
    private func restore(_ target: TimelineLayout.Target) {
        switch target {
        case .cut(let cut):
            model?.perform(.selectCut(cut))
            model?.perform(.deleteSelection)
        case .edge(let segment, let edge):
            model?.perform(.joinSegment(edge == .end ? segment : segment - 1))
        case .body, .outside:
            break
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let x = convert(event.locationInWindow, from: nil).x
        switch drag {
        case .playhead:
            model?.perform(.setPlayhead(layout.time(atX: x)))
        case .edge(let segment, let edge, let from, let downX):
            let time = layout.time(from, movedBy: x - downX)
            model?.perform(edge == .start ? .setSegmentStart(index: segment, time) : .setSegmentEnd(index: segment, time))
            showEdge(edge, ofSegment: segment)
            lastDragX = x
            magnifyAfterPause()
        case nil:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(magnifyAroundDraggedEdge), object: nil)
        if case .edge = drag { model?.endGesture() }
        drag = nil
        magnified = nil
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    /// Starts the wait again; when the pointer has held still for the whole of it, the timeline is magnified.
    private func magnifyAfterPause() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(magnifyAroundDraggedEdge), object: nil)
        guard magnified == nil else { return }
        // The pointer is tracked in a run loop mode of its own, so the default mode would not fire until release.
        perform(#selector(magnifyAroundDraggedEdge), with: nil, afterDelay: Self.pauseBeforeMagnifying, inModes: [.common])
    }

    /// Magnifies the timeline around the dragged edge, which stays where it is drawn.
    @objc private func magnifyAroundDraggedEdge() {
        guard case .edge(let segment, let edge, _, _) = drag, segments.indices.contains(segment) else { return }
        let layout = self.layout
        let scale = Self.magnifiedFrameWidth * frameRate
        guard scale > layout.pointsPerSecond else { return }
        let time = edge == .start ? segments[segment].start : segments[segment].end
        magnified = layout.zoomed(to: scale, keeping: time, atX: layout.x(for: time))
        drag = .edge(segment: segment, edge, from: time, downX: lastDragX)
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
