// ABOUTME: The zoom tool's part of the window's state: which zoom regions there are, which is selected, and what the preview shows of them.
// ABOUTME: Every change is made by the editor; this only chooses the tool and the frame the region is worked on.

import MutoCore

extension AppModel {
    var zoomRegions: [ZoomRegion] { project?.zoom ?? [] }

    /// The zoom track is shown once there is a region, and while the zoom tool could add one.
    var showsZoomTrack: Bool { hasSource && (tool == .zoom || !zoomRegions.isEmpty) }

    /// The zoom regions as the preview shows them. The crop tool shows the whole frame, and the zoom tool the whole crop,
    /// on which a region's viewport is drawn as a rectangle.
    private var previewedZoom: PlannedZoom? {
        guard tool != .crop, tool != .zoom, let source, let project else { return nil }
        return plannedZoom(of: project, in: source.renderer.info)
    }

    /// The viewport of the frame at the playhead, as fractions of the crop, or nil where the whole crop is shown.
    var zoomViewportAtPlayhead: Viewport? {
        guard let source, let project, let zoom = plannedZoom(of: project, in: source.renderer.info) else { return nil }
        return zoom.viewport(at: playhead).map { $0.asFractions(of: zoom.frame) }
    }

    /// The viewport of the region at `index` once it has eased in, as fractions of the crop.
    func zoomViewport(ofRegion index: Int) -> Viewport? {
        guard let source, let project, project.zoom.indices.contains(index),
              let zoom = plannedZoom(of: project, in: source.renderer.info) else { return nil }
        return project.zoom[index].viewport(in: zoom.frame).asFractions(of: zoom.frame)
    }

    /// A renderer of the frames the preview shows of `source`.
    func previewRenderer(of source: OpenSource) -> any FrameRenderer {
        (previewedZoom.map { source.renderer.zoomed(by: $0) } ?? source.renderer.cropped(to: previewedCrop)).captioned(previewedCaptions)
    }

    /// Whether the region's viewport has fewer source pixels than the output, so that its frames are enlarged and soft.
    func zoomIsSoft(_ index: Int) -> Bool {
        guard zoomRegions.indices.contains(index), let frameSize, let outputSize else { return false }
        return Double(frameSize.width) / zoomRegions[index].scale < Double(outputSize.width) - 0.5
    }

    /// Selects a region with the zoom tool, and shows a frame it is in.
    func selectZoom(_ index: Int) {
        guard zoomRegions.indices.contains(index) else { return }
        setPlaying(false)
        tool = .zoom
        perform(.selectZoom(index))
        if !zoomRegions[index].range.contains(playhead) {
            perform(.setPlayhead(zoomRegions[index].range.start))
        }
    }

    /// Adds a region at `time`, or at the playhead, centred at a place in the crop when one is given.
    /// Where a region already is, that one is selected and left as it is.
    func addZoom(at time: Time? = nil, x: Double? = nil, y: Double? = nil) {
        guard let editor = source?.editor else { return }
        setPlaying(false)
        tool = .zoom
        let count = zoomRegions.count
        editor.beginGesture()
        editor.addZoom(at: time)
        if let x, let y, let added = editor.selectedZoom, editor.project.zoom.count > count {
            editor.setZoomCenter(added, x: x, y: y)
        }
        editor.endGesture()
        if let selected = editor.selectedZoom, !zoomRegions[selected].range.contains(playhead) {
            perform(.setPlayhead(zoomRegions[selected].range.start))
        }
    }

    /// Leaving the zoom tool leaves its region. The preview shows the whole crop with the tool and the zoomed frames without it.
    func zoomToolChanged(from old: EditTool) {
        guard tool == .zoom || old == .zoom else { return }
        if tool != .zoom { perform(.selectZoom(nil)) }
        noteRowsUnderPreview()
        if isPlaying { setPlaying(true) }
        refreshPreview()
    }
}
