// ABOUTME: A frame made ready for the preview, and the view that shows one.
// ABOUTME: The frame goes to the screen as a surface, so that showing it costs the main thread next to nothing.

import IOSurface
import MutoAdapters
import MutoCore
import SwiftUI

struct PreviewFrame: @unchecked Sendable {
    private let pixels: PixelBuffer
    /// Nothing writes to it once it is made.
    fileprivate let surface: IOSurface

    /// Makes the surface away from the main thread, since that copies the whole frame.
    nonisolated static func of(_ pixels: PixelBuffer) async throws -> PreviewFrame {
        PreviewFrame(pixels: pixels, surface: try pixels.makeSurface())
    }

    var aspectRatio: Double { Double(pixels.size.width) / Double(max(pixels.size.height, 1)) }
}

/// Shows a frame over the whole of the view.
struct PreviewFrameView: NSViewRepresentable {
    let frame: PreviewFrame

    func makeNSView(context: Context) -> NSView {
        let view = PassiveView()
        let layer = CALayer()
        layer.isOpaque = true
        layer.contentsGravity = .resize
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        CATransaction.begin()
        // A layer fades to its next contents unless told not to.
        CATransaction.setDisableActions(true)
        view.layer?.contents = frame.surface
        CATransaction.commit()
    }

    /// Leaves the pointer to the views around it.
    private final class PassiveView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
