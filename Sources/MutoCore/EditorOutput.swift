// ABOUTME: The editor's output settings: the crop, size, speed, frame rate, loop mode and quality of what is exported.
// ABOUTME: A size is set by width, height or scale; setting one replaces the others, so the project stays valid.

extension Editor {
    /// The size of the frame the output is made from: the crop, or the whole source frame.
    public var frameSize: PixelSize {
        MutoCore.frameSize(of: project, in: source)
    }

    /// The size of the output in pixels.
    public var outputSize: PixelSize {
        MutoCore.outputSize(of: project, frame: frameSize)
    }

    /// Sets the crop, moved and shrunk to lie inside the source frame. Nil, or the whole frame, removes it.
    /// The output keeps its pixels for each pixel of the source, so its size changes with the crop's.
    public func setCrop(_ crop: PixelRect?) {
        let whole = source.pixelSize
        var kept = crop ?? PixelRect(x: 0, y: 0, width: whole.width, height: whole.height)
        kept.width = min(max(kept.width, 1), whole.width)
        kept.height = min(max(kept.height, 1), whole.height)
        kept.x = min(max(kept.x, 0), whole.width - kept.width)
        kept.y = min(max(kept.y, 0), whole.height - kept.height)
        let crop = kept.size == whole ? nil : kept
        guard crop != project.crop else { return }
        let scale = project.scale ?? Double(outputSize.width) / Double(max(frameSize.width, 1))
        edit { project in
            project.crop = crop
            project.width = nil
            project.height = nil
            project.scale = scale < 1 ? scale : nil
        }
    }

    /// Output frames per second. Nil when the output keeps the source's own frames and delays.
    public var frameRate: Double? {
        switch (project.fps, source.frameDurations) {
        case (.fixed(let fps), _): fps
        case (.source, _), (nil, _?): nil
        case (nil, nil): defaultFrameRate(forNominalRate: source.nominalFrameRate)
        }
    }

    /// Sets the width, from one pixel to the width of the frame. The height follows from the frame's shape.
    public func setOutputWidth(_ width: Int) {
        let width = min(max(width, 1), frameSize.width)
        setSize { $0.width = width == frameSize.width ? nil : width }
    }

    /// Sets the height, from one pixel to the height of the frame. The width follows from the frame's shape.
    public func setOutputHeight(_ height: Int) {
        let height = min(max(height, 1), frameSize.height)
        setSize { $0.height = height == frameSize.height ? nil : height }
    }

    /// Sets the size as a multiple of the frame's, no more than 1.
    public func setOutputScale(_ scale: Double) {
        guard scale > 0 else { return }
        setSize { $0.scale = scale >= 1 ? nil : scale }
    }

    /// Sets the speed, from 0.25 to 4.
    public func setSpeed(_ speed: Double) {
        edit { $0.speed = min(max(speed, speedRange.lowerBound), speedRange.upperBound) }
    }

    /// Nil puts back the default for the source. A rate the source cannot have is not set.
    public func setFrameRate(_ rate: FrameRate?) {
        switch rate {
        case .fixed(let fps) where !(fps.isFinite && fps > 0): return
        case .source where source.frameDurations == nil: return
        default: edit { $0.fps = rate }
        }
    }

    public func setLoop(_ loop: LoopMode) {
        edit { $0.loop = loop }
    }

    /// Sets the quality, from 1 to 100.
    public func setQuality(_ quality: Int) {
        edit { $0.quality = min(max(quality, 1), 100) }
    }

    private func setSize(_ change: (inout Project) -> Void) {
        edit { project in
            project.width = nil
            project.height = nil
            project.scale = nil
            change(&project)
        }
    }
}
