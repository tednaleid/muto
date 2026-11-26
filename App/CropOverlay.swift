// ABOUTME: The crop tool over the preview: the crop rectangle with handles, the frame outside it dimmed, and a bar to apply or cancel.
// ABOUTME: Pointer movement is turned into source pixels here; the rules for a drag are CropDrag's in Core.

import MutoCore
import SwiftUI

struct CropOverlay: View {
    let model: AppModel
    @State private var drag: CropDrag?
    /// The handle under the pointer, which chooses the pointer's shape.
    @State private var hovered: CropHandle?

    /// How near the pointer must be to an edge to take hold of it, in points.
    private static let reach = 10.0
    private static let handleSide = 9.0

    var body: some View {
        GeometryReader { geometry in
            if let frame = model.sourceFrameSize, let crop = model.cropDraft {
                let shown = Self.fitted(frame, in: geometry.size)
                let scale = shown.width / Double(max(frame.width, 1))
                let rect = CGRect(
                    x: shown.minX + Double(crop.x) * scale, y: shown.minY + Double(crop.y) * scale,
                    width: Double(crop.width) * scale, height: Double(crop.height) * scale
                )
                ZStack {
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: geometry.size))
                        path.addRect(rect)
                    }
                    .fill(Color.black.opacity(0.6), style: FillStyle(eoFill: true))
                    Path { $0.addRect(rect) }
                        .stroke(Color.white, lineWidth: 1)
                    let handles = Self.handlePoints(of: rect)
                    ForEach(handles.indices, id: \.self) { index in
                        Rectangle()
                            .fill(Color.white)
                            .frame(width: Self.handleSide, height: Self.handleSide)
                            .position(handles[index])
                    }
                }
                .contentShape(Rectangle())
                .gesture(dragGesture(of: crop, in: frame, origin: shown.origin, scale: scale))
                .onContinuousHover { phase in
                    if case .active(let point) = phase {
                        hovered = cropHandle(
                            atX: (point.x - shown.minX) / scale, y: (point.y - shown.minY) / scale, of: crop, reach: Self.reach / scale
                        )
                    } else {
                        hovered = nil
                    }
                }
                .pointerStyle((drag?.handle ?? hovered).map { Self.pointerStyle(for: $0, dragging: drag != nil) })
                .accessibilityLabel("Crop rectangle, \(crop.width) by \(crop.height) pixels")
            }
        }
        .overlay(alignment: .bottom) { bar.padding(12) }
    }

    /// The frame's rectangle when it is fitted into `area`, keeping its shape, as the preview image is.
    private static func fitted(_ frame: PixelSize, in area: CGSize) -> CGRect {
        let scale = min(area.width / Double(max(frame.width, 1)), area.height / Double(max(frame.height, 1)))
        let size = CGSize(width: Double(frame.width) * scale, height: Double(frame.height) * scale)
        return CGRect(x: (area.width - size.width) / 2, y: (area.height - size.height) / 2, width: size.width, height: size.height)
    }

    /// The corners and the middles of the edges.
    private static func handlePoints(of rect: CGRect) -> [CGPoint] {
        let middle = CGPoint(x: rect.midX, y: rect.midY)
        return [rect.minY, rect.midY, rect.maxY].flatMap { row in
            [rect.minX, rect.midX, rect.maxX].map { CGPoint(x: $0, y: row) }
        }
        .filter { $0 != middle }
    }

    /// A resize arrow for an edge or a corner, and a hand for the inside of the rectangle, closed while it is dragged.
    private static func pointerStyle(for handle: CropHandle, dragging: Bool) -> PointerStyle {
        switch handle {
        case .topLeft: .frameResize(position: .topLeading)
        case .top: .frameResize(position: .top)
        case .topRight: .frameResize(position: .topTrailing)
        case .left: .frameResize(position: .leading)
        case .right: .frameResize(position: .trailing)
        case .bottomLeft: .frameResize(position: .bottomLeading)
        case .bottom: .frameResize(position: .bottom)
        case .bottomRight: .frameResize(position: .bottomTrailing)
        case .body: dragging ? .grabActive : .grabIdle
        }
    }

    private func dragGesture(of crop: PixelRect, in frame: PixelSize, origin: CGPoint, scale: Double) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                if drag == nil {
                    let x = (value.startLocation.x - origin.x) / scale
                    let y = (value.startLocation.y - origin.y) / scale
                    guard let handle = cropHandle(atX: x, y: y, of: crop, reach: Self.reach / scale) else { return }
                    drag = CropDrag(start: crop, handle: handle, frame: frame, aspect: model.cropAspectValue)
                }
                let across = Int((value.translation.width / scale).rounded())
                let down = Int((value.translation.height / scale).rounded())
                model.cropDraft = drag?.rect(movedBy: across, down)
            }
            .onEnded { _ in drag = nil }
    }

    /// The shape to hold, the rectangle's size, and the buttons that end the tool. Return applies and Escape cancels.
    private var bar: some View {
        HStack(spacing: 10) {
            Picker("Shape", selection: Binding(get: { model.cropAspect }, set: { model.setCropAspect($0) })) {
                ForEach(CropAspect.choices, id: \.self) { Text($0.label).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            if let crop = model.cropDraft {
                Text("\(crop.width) \u{00D7} \(crop.height)")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Button("Reset") { model.resetCrop() }
            Button("Cancel") { model.cancelCrop() }
                .keyboardShortcut(.cancelAction)
            Button("Apply") { model.applyCrop() }
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
    }
}
