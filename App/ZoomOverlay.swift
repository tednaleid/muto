// ABOUTME: The zoom tool over the preview: the viewport of the frame at the playhead as a rectangle on the whole crop, with the rest dimmed,
// ABOUTME: and a rectangle with handles: a region's viewport, or the whole crop where there is no region, which a corner drag makes into one.

import MutoCore
import SwiftUI

struct ZoomOverlay: View {
    /// What a drag holds: the whole rectangle, or the corner opposite the one that stays where it is.
    private enum Hold: Equatable {
        case body
        case corner(rightward: Bool, downward: Bool)
    }

    /// The region being dragged, what is held, and the viewport as fractions of the crop when the drag began.
    private struct Drag {
        let index: Int
        let hold: Hold
        let rect: CGRect
    }

    let model: AppModel
    @State private var drag: Drag?
    /// The drag in progress began outside the rectangle.
    @State private var missed = false
    @State private var pointer: CGPoint?

    /// How near the pointer must be to a corner to take hold of it, in points.
    private static let reach = 10.0
    private static let handleSide = 9.0
    /// Shorter than this, a drag is a click.
    private static let clickDistance = 3.0

    var body: some View {
        GeometryReader { geometry in
            if let output = model.outputSize {
                let shown = model.previewRect(of: output, in: geometry.size)
                // The rectangle stays on show while frames play. Taking hold of it stops them.
                let part: CGRect? = heldPart ?? Self.wholeCrop
                let rect = part.map { Self.rect(of: $0, in: shown) }
                // What the frame at the playhead shows, which eases between the whole crop and a region's viewport.
                let current = model.zoomViewportAtPlayhead.map {
                    Self.rect(of: CGRect(x: $0.x, y: $0.y, width: $0.width, height: $0.height), in: shown)
                }
                ZStack {
                    if let lit = current ?? rect {
                        Path { path in
                            path.addRect(shown)
                            path.addRect(lit)
                        }
                        .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                        Path { $0.addRect(lit) }
                            .stroke(Color.white, lineWidth: 1)
                    }
                    if let rect {
                        Path { $0.addRect(rect) }
                            .stroke(Color(nsColor: TimelineBarView.selectionColor), lineWidth: 2)
                        ForEach(Array(Self.corners(of: rect).enumerated()), id: \.offset) { corner in
                            Rectangle()
                                .fill(Color.white)
                                .frame(width: Self.handleSide, height: Self.handleSide)
                                .position(corner.element)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(dragGesture(part: part, shown: shown))
                .onContinuousHover { phase in
                    if case .active(let point) = phase { pointer = point } else { pointer = nil }
                }
                .pointerStyle(pointerStyle(rect: rect))
                .accessibilityLabel(model.heldZoom == nil ? "The whole frame, which a corner drag zooms in on" : "Viewport of the zoom region")
            }
        }
    }

    private static let wholeCrop = CGRect(x: 0, y: 0, width: 1, height: 1)

    /// The viewport of the selected region, or of the one the playhead is in, as fractions of the crop.
    private var heldPart: CGRect? {
        guard let index = model.heldZoom, let viewport = model.zoomViewport(ofRegion: index) else { return nil }
        return CGRect(x: viewport.x, y: viewport.y, width: viewport.width, height: viewport.height)
    }

    /// The region a drag that takes hold of the rectangle is of. Where there is no region, a corner begins one at the playhead
    /// that shows the whole crop; the whole crop itself has nowhere to be moved to.
    private func regionToDrag(by hold: Hold) -> Int? {
        if let index = model.heldZoom {
            if model.selectedZoom != index { model.selectZoom(index) }
            model.beginGesture()
            return index
        }
        guard hold != .body else { return nil }
        model.beginGesture()
        guard let index = model.beginZoomAtPlayhead() else {
            model.endGesture()
            return nil
        }
        return index
    }

    private static func rect(of part: CGRect, in shown: CGRect) -> CGRect {
        CGRect(
            x: shown.minX + part.minX * shown.width, y: shown.minY + part.minY * shown.height,
            width: part.width * shown.width, height: part.height * shown.height
        )
    }

    private static func corners(of rect: CGRect) -> [CGPoint] {
        [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
         CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY)]
    }

    /// What a pointer at `point` takes hold of: a corner within reach, or the inside of the rectangle.
    private static func hold(at point: CGPoint, of rect: CGRect) -> Hold? {
        for (index, corner) in corners(of: rect).enumerated() where abs(point.x - corner.x) <= reach && abs(point.y - corner.y) <= reach {
            return .corner(rightward: index % 2 == 1, downward: index >= 2)
        }
        return rect.contains(point) ? .body : nil
    }

    private func pointerStyle(rect: CGRect?) -> PointerStyle? {
        guard let pointer, let rect, let hold = drag?.hold ?? Self.hold(at: pointer, of: rect) else { return nil }
        switch hold {
        // The whole crop has nowhere to be moved to, so only its corners are held.
        case .body: return model.heldZoom == nil ? nil : (drag == nil ? .grabIdle : .grabActive)
        case .corner(let rightward, let downward):
            return .frameResize(position: rightward == downward ? (rightward ? .bottomTrailing : .topLeading) : (rightward ? .topTrailing : .bottomLeading))
        }
    }

    private func dragGesture(part: CGRect?, shown: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if drag == nil, !missed {
                    guard let part, let hold = Self.hold(at: value.startLocation, of: Self.rect(of: part, in: shown)),
                          let index = regionToDrag(by: hold) else {
                        missed = true
                        return
                    }
                    drag = Drag(index: index, hold: hold, rect: part)
                }
                // A region deleted in the middle of its drag leaves another at its index.
                guard let drag, model.selectedZoom == drag.index,
                      hypot(value.translation.width, value.translation.height) >= Self.clickDistance else { return }
                let across = value.translation.width / shown.width
                let down = value.translation.height / shown.height
                switch drag.hold {
                case .body:
                    model.perform(.setZoomCenter(index: drag.index, x: drag.rect.midX + across, y: drag.rect.midY + down))
                case .corner(let rightward, let downward):
                    let anchor = ZoomAnchor(
                        x: rightward ? drag.rect.minX : drag.rect.maxX, y: downward ? drag.rect.minY : drag.rect.maxY,
                        rightward: rightward, downward: downward
                    )
                    let place = anchor.place(
                        draggedTowardX: (rightward ? drag.rect.maxX : drag.rect.minX) + across,
                        y: (downward ? drag.rect.maxY : drag.rect.minY) + down
                    )
                    model.perform(.setZoomViewport(index: drag.index, scale: place.scale, x: place.x, y: place.y))
                }
            }
            .onEnded { _ in
                if let drag { model.endZoomDrag(of: drag.index) }
                drag = nil
                missed = false
            }
    }
}

extension ContentView {
    /// What the hint line says of the selected zoom region, or of the zoom tool when none is selected.
    var zoomHint: String? {
        if let index = model.selectedZoom, model.zoomRegions.indices.contains(index) {
            let region = model.zoomRegions[index]
            let percent = Int((region.scale * 100).rounded())
            let soft = model.zoomIsSoft(index) ? " \u{00B7} enlarged past the source's pixels, so it will be soft" : ""
            return String(format: "Zoom region %d of %d \u{00B7} %d%% \u{00B7} %.2f s", index + 1, model.zoomRegions.count, percent, region.range.duration.seconds)
                + soft + " \u{00B7} drag the rectangle, or an end of its bar to change its length \u{00B7} \u{232B} to delete"
        }
        return model.tool == .zoom ? "Drag a corner of the frame inward to zoom in from the playhead, or double-click the zoom track" : nil
    }
}
