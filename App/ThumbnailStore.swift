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
    /// The keys of `images`, oldest first.
    private var loaded: [Int] = []
    private var waiting: [Int] = []
    private var isRendering = false

    /// Enough for many rescalings of the timeline before anything is rendered twice.
    private static let capacity = 400
    /// More than one timeline's worth of tiles. Older requests are for a scale no longer on screen.
    private static let waitingLimit = 64
    private static let maxDimension = 160

    init(renderer: any FrameRenderer) {
        self.renderer = renderer
        self.size = renderer.info.pixelSize.scaled(toFit: Self.maxDimension)
    }

    /// The thumbnail for `time` if it is ready. If not, it is requested, `onLoad` is called when it arrives,
    /// and the result is the ready thumbnail nearest in time, if one lies within `reach`.
    func image(at time: Time, orWithin reach: Time) -> CGImage? {
        let key = Self.key(time)
        if let image = images[key] { return image }
        waiting.removeAll { $0 == key }
        waiting.append(key)
        waiting.removeFirst(max(0, waiting.count - Self.waitingLimit))
        renderWaiting()
        guard let nearest = loaded.min(by: { abs($0 - key) < abs($1 - key) }), abs(nearest - key) <= Self.key(reach) else {
            return nil
        }
        return images[nearest]
    }

    private static func key(_ time: Time) -> Int {
        Int((time.seconds * 1000).rounded())
    }

    private func renderWaiting() {
        guard !isRendering else { return }
        isRendering = true
        Task {
            while let key = waiting.popLast() {
                let frame = try? await renderer.frame(at: Time(seconds: Double(key) / 1000), size: size)
                guard let image = try? frame?.makeCGImage() else { continue }
                if loaded.count >= Self.capacity { images[loaded.removeFirst()] = nil }
                if images.updateValue(image, forKey: key) == nil { loaded.append(key) }
                onLoad?()
            }
            isRendering = false
        }
    }
}
