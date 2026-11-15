// ABOUTME: The timeline bar: the kept range, two trim handles and the playhead, drawn with AppKit.
// ABOUTME: Positions and hit testing come from Core's TimelineGeometry; this file only draws and forwards drags.

import AppKit
import MutoCore
import SwiftUI

struct TimelineBar: NSViewRepresentable {
    let model: AppModel

    func makeNSView(context: Context) -> TimelineBarView {
        let view = TimelineBarView()
        view.model = model
        return view
    }

    func updateNSView(_ view: TimelineBarView, context: Context) {
        view.duration = model.duration
        view.playhead = model.playhead
        view.trimStart = model.segments.first?.start ?? .zero
        view.trimEnd = model.segments.last?.end ?? model.duration
        view.needsDisplay = true
    }
}

final class TimelineBarView: NSView {
    weak var model: AppModel?
    var duration: Time = .zero
    var playhead: Time = .zero
    var trimStart: Time = .zero
    var trimEnd: Time = .zero

    private var dragTarget: TimelineGeometry.Target?

    private static let inset = 12.0
    private static let grabDistance = 8.0
    private static let handleWidth = 6.0

    override var isFlipped: Bool { true }

    private var geometry: TimelineGeometry {
        TimelineGeometry(duration: duration, width: bounds.width, inset: Self.inset)
    }

    override func draw(_ dirtyRect: NSRect) {
        let track = bounds.insetBy(dx: Self.inset, dy: 8)
        NSColor(white: 0.22, alpha: 1).setFill()
        NSBezierPath(roundedRect: track, xRadius: 6, yRadius: 6).fill()
        guard duration.seconds > 0 else { return }

        let startX = geometry.x(for: trimStart)
        let endX = geometry.x(for: trimEnd)
        let kept = NSRect(x: startX, y: track.minY, width: max(endX - startX, 1), height: track.height)
        NSColor.controlAccentColor.withAlphaComponent(0.55).setFill()
        NSBezierPath(roundedRect: kept, xRadius: 4, yRadius: 4).fill()

        NSColor.white.setFill()
        for x in [startX, endX] {
            let handle = NSRect(x: x - Self.handleWidth / 2, y: track.minY - 3, width: Self.handleWidth, height: track.height + 6)
            NSBezierPath(roundedRect: handle, xRadius: 3, yRadius: 3).fill()
        }

        NSColor.systemRed.setFill()
        NSRect(x: geometry.x(for: playhead) - 1, y: 0, width: 2, height: bounds.height).fill()
    }

    override func mouseDown(with event: NSEvent) {
        guard duration.seconds > 0 else { return }
        let x = convert(event.locationInWindow, from: nil).x
        let target = geometry.target(atX: x, trimStart: trimStart, trimEnd: trimEnd, grabDistance: Self.grabDistance)
        dragTarget = target
        if target != .playhead { model?.beginGesture() }
        drag(to: x)
    }

    override func mouseDragged(with event: NSEvent) {
        drag(to: convert(event.locationInWindow, from: nil).x)
    }

    override func mouseUp(with event: NSEvent) {
        if let dragTarget, dragTarget != .playhead { model?.endGesture() }
        dragTarget = nil
    }

    private func drag(to x: Double) {
        let time = geometry.time(atX: x)
        switch dragTarget {
        case .trimStart: model?.perform(.setTrimStart(time))
        case .trimEnd: model?.perform(.setTrimEnd(time))
        case .playhead: model?.perform(.setPlayhead(time))
        case nil: break
        }
    }
}
