// ABOUTME: Fits the window to the output's size, so the preview shows the output at the size it will have.
// ABOUTME: Kept apart from the model's state because it only measures and moves the window.

import AppKit
import MutoCore

extension AppModel {
    /// Resizes the window so the preview shows one output pixel per screen pixel, or as near as the screen allows.
    func fitWindow(to outputSize: PixelSize) {
        // The fit chooses the preview's size, so a height remembered for rows that came or went is not put back after it.
        previewHeightToKeep = nil
        guard let window = NSApp.windows.first(where: { $0.isVisible && !($0 is NSPanel) }),
              let content = window.contentView, let screen = window.screen, previewArea.height > 0 else { return }
        // Everything in the window that is not the preview: the title bar, the transport and the timeline.
        let chromeHeight = window.frame.height - previewArea.height
        let chromeWidth = window.frame.width - content.frame.width
        let visible = screen.visibleFrame
        let limit = PointSize(width: visible.width - chromeWidth, height: visible.height - chromeHeight)
        let preview = PreviewFit.pointSize(of: outputSize, displayScale: window.backingScaleFactor, limit: limit)
        let size = NSSize(
            width: max(window.minSize.width, preview.width + chromeWidth),
            height: max(window.minSize.height, preview.height + chromeHeight)
        )
        // Keep the top left corner where it is, unless that would put part of the window off the screen.
        var origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - size.height)
        origin.x = max(visible.minX, min(origin.x, visible.maxX - size.width))
        origin.y = max(visible.minY, min(origin.y, visible.maxY - size.height))
        window.setFrame(NSRect(origin: origin, size: size), display: true, animate: true)
    }

    /// Makes the window taller or shorter by what rows under the preview took from it or gave back,
    /// so the preview keeps the size it had.
    func keepPreviewHeight() {
        guard let kept = previewHeightToKeep else { return }
        previewHeightToKeep = nil
        guard let window = NSApp.windows.first(where: { $0.isVisible && !($0 is NSPanel) }), let screen = window.screen else { return }
        let change = kept - previewArea.height
        guard abs(change) >= 1 else { return }
        let visible = screen.visibleFrame
        let height = min(max(window.frame.height + change, window.minSize.height), visible.height)
        // The top left corner stays where it is, unless that would put part of the window off the screen.
        let y = max(visible.minY, min(window.frame.maxY - height, visible.maxY - height))
        window.setFrame(NSRect(x: window.frame.minX, y: y, width: window.frame.width, height: height), display: true)
    }
}
