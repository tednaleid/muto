// ABOUTME: The editor's output settings: the size, speed, frame rate, loop mode and quality of what is exported.
// ABOUTME: A size is set by width, height or scale; setting one replaces the others, so the project stays valid.

extension Editor {
    /// The size of the output in pixels.
    public var outputSize: PixelSize {
        MutoCore.outputSize(of: project, frame: source.pixelSize)
    }

    /// Output frames per second. Nil when the output keeps the source's own frames and delays.
    public var frameRate: Double? {
        switch (project.fps, source.frameDurations) {
        case (.fixed(let fps), _): fps
        case (.source, _), (nil, _?): nil
        case (nil, nil): defaultFrameRate(forNominalRate: source.nominalFrameRate)
        }
    }

    /// Sets the width, from one pixel to the width of the source. The height follows from the frame's shape.
    public func setOutputWidth(_ width: Int) {
        let width = min(max(width, 1), source.pixelSize.width)
        setSize { $0.width = width == source.pixelSize.width ? nil : width }
    }

    /// Sets the height, from one pixel to the height of the source. The width follows from the frame's shape.
    public func setOutputHeight(_ height: Int) {
        let height = min(max(height, 1), source.pixelSize.height)
        setSize { $0.height = height == source.pixelSize.height ? nil : height }
    }

    /// Sets the size as a multiple of the source's, no more than 1.
    public func setOutputScale(_ scale: Double) {
        guard scale > 0 else { return }
        setSize { $0.scale = scale >= 1 ? nil : scale }
    }

    /// Sets the speed, from 0.25 to 4.
    public func setSpeed(_ speed: Double) {
        edit { $0.speed = min(max(speed, speedRange.lowerBound), speedRange.upperBound) }
    }

    /// Nil puts back the default for the source.
    public func setFrameRate(_ rate: FrameRate?) {
        edit { $0.fps = rate }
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
