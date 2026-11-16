// ABOUTME: Thumbnails of the open source for the timeline, rendered on demand and kept in memory.
// ABOUTME: The newest request is rendered first, because it is the one on screen.

import CoreGraphics
import MutoAdapters
import MutoCore

@MainActor
final class ThumbnailStore {
    /// Called each time a thumbnail becomes available.
    var onLoad: (() -> Void)?

    private let renderer: any FrameRenderer
    private let size: PixelSize
    private var images: [Int: CGImage] = [:]
    private var waiting: [Int] = []
    private var isRendering = false

    /// Enough for many rescalings of the timeline before anything is rendered twice.
    private static let capacity = 400
    private static let maxDimension = 160

    init(renderer: any FrameRenderer) {
        self.renderer = renderer
        self.size = renderer.info.pixelSize.scaled(toFit: Self.maxDimension)
    }

    /// The thumbnail for `time` if it is ready. If not, it is requested and `onLoad` is called when it arrives.
    func image(at time: Time) -> CGImage? {
        let key = Int((time.seconds * 1000).rounded())
        if let image = images[key] { return image }
        waiting.removeAll { $0 == key }
        waiting.append(key)
        renderWaiting()
        return nil
    }

    private func renderWaiting() {
        guard !isRendering else { return }
        isRendering = true
        Task {
            while let key = waiting.popLast() {
                let frame = try? await renderer.frame(at: Time(seconds: Double(key) / 1000), size: size)
                guard let image = try? frame?.makeCGImage() else { continue }
                if images.count >= Self.capacity { images.removeAll() }
                images[key] = image
                onLoad?()
            }
            isRendering = false
        }
    }
}
