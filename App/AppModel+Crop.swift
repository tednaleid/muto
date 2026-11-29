// ABOUTME: The crop tool's session: the rectangle being drawn over the whole frame, and the shape it is held to.
// ABOUTME: The project changes only when the rectangle is applied, as one editor action.

import MutoCore

/// The shape the crop rectangle is held to while it is dragged.
enum CropAspect: Hashable {
    case free
    /// The shape of the source frame.
    case original
    case ratio(Int, Int)

    static let choices: [CropAspect] = [.free, .original, .ratio(1, 1), .ratio(4, 3), .ratio(16, 9), .ratio(9, 16)]

    var label: String {
        switch self {
        case .free: "Free"
        case .original: "Original"
        case .ratio(let width, let height): "\(width):\(height)"
        }
    }

    /// Width over height, or nil when any shape is allowed.
    func value(in frame: PixelSize) -> Double? {
        switch self {
        case .free: nil
        case .original: Double(frame.width) / Double(max(frame.height, 1))
        case .ratio(let width, let height): Double(width) / Double(height)
        }
    }
}

extension AppModel {
    var sourceFrameSize: PixelSize? { source?.renderer.info.pixelSize }

    private var wholeFrame: PixelRect? {
        sourceFrameSize.map { PixelRect(x: 0, y: 0, width: $0.width, height: $0.height) }
    }

    /// Width over height of the shape the crop rectangle is held to, or nil when it is free.
    var cropAspectValue: Double? {
        sourceFrameSize.flatMap { cropAspect.value(in: $0) }
    }

    /// The crop tool starts from the project's crop and shows the whole frame; the other tools show the output.
    func toolChanged(from old: EditTool) {
        // A drag or a run of typing that the old tool's views began ends with them; they are gone before they could end it.
        endGesture()
        textToolChanged(from: old)
        zoomToolChanged(from: old)
        guard tool == .crop || old == .crop else { return }
        cropDraft = tool == .crop ? (project?.crop ?? wholeFrame) : nil
        cropAspect = .free
        if isPlaying { setPlaying(true) }
        refreshPreview()
    }

    func applyCrop() {
        if let cropDraft { perform(.setCrop(cropDraft)) }
        tool = .select
    }

    func cancelCrop() {
        tool = .select
    }

    /// Puts the rectangle back to the whole frame, or as much of it as has the shape being held.
    func resetCrop() {
        cropDraft = wholeFrame.map { whole in cropAspectValue.map { whole.fitted(toAspect: $0) } ?? whole }
    }

    /// Holds the rectangle to a shape, and fits it to that shape inside itself.
    func setCropAspect(_ aspect: CropAspect) {
        cropAspect = aspect
        if let value = cropAspectValue, let draft = cropDraft {
            cropDraft = draft.fitted(toAspect: value)
        }
    }
}
