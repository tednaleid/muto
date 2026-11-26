// ABOUTME: Thumbnails of the open source for the timeline, rendered on demand and kept in memory.
// ABOUTME: Only what the timeline last drew is rendered, in order of time, which is the order a GIF decodes quickly in.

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
    private var waiting: Set<Int> = []
    /// The thumbnail rendered last, which the next one follows when it can.
    private var lastRendered = 0
    private var isRendering = false

    /// Enough for many rescalings of the timeline before anything is rendered twice.
    private static let capacity = 400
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
        waiting.insert(key)
        renderWaiting()
        guard let nearest = loaded.min(by: { abs($0 - key) < abs($1 - key) }), abs(nearest - key) <= Self.key(reach) else {
            return nil
        }
        return images[nearest]
    }

    private static func key(_ time: Time) -> Int {
        Int((time.seconds * 1000).rounded())
    }

    /// The earliest request after the thumbnail rendered last, or the earliest of all when none is later.
    private func nextWaiting() -> Int? {
        waiting.filter { $0 > lastRendered }.min() ?? waiting.min()
    }

    private func renderWaiting() {
        guard !isRendering else { return }
        isRendering = true
        Task {
            while let key = nextWaiting() {
                lastRendered = key
                waiting.remove(key)
                let frame = try? await renderer.frame(at: Time(seconds: Double(key) / 1000), size: size)
                guard let image = try? frame?.makeCGImage() else { continue }
                // The timeline asks again for what it still shows when it draws the new thumbnail,
                // so requests from a scale or a place it has left are dropped here.
                waiting.removeAll()
                if loaded.count >= Self.capacity { images[loaded.removeFirst()] = nil }
                if images.updateValue(image, forKey: key) == nil { loaded.append(key) }
                onLoad?()
            }
            isRendering = false
        }
    }
}
