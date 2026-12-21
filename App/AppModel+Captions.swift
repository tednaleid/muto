// ABOUTME: The text tool's part of the window's state: which captions there are, which is selected, and adding one.
// ABOUTME: Every change is made by the editor; this only chooses the tool and shows the caption being worked on.

import MutoCore

/// How a caption's text field takes the keyboard.
enum CaptionTextFocus {
    /// With the insertion point at the end of the text.
    case atEnd
    /// With the whole text selected, so that typing replaces it.
    case selectingAll
}

/// A part of the window with text fields in it.
enum TypingPlace {
    case settings
    case captionRow
    case linkField
}

extension AppModel {
    /// Whether a text field has the keyboard.
    var isTyping: Bool { !typingIn.isEmpty }

    /// Notes that a part of the window's text field took the keyboard or gave it up. Each part answers only for its own field.
    func setTyping(_ typing: Bool, in place: TypingPlace) {
        if typing { typingIn.insert(place) } else { typingIn.remove(place) }
    }

    var captions: [Caption] { project?.captions ?? [] }

    /// The captions as they are drawn, in the project's order.
    var drawnCaptions: [PlannedCaption] { project.map { plannedCaptions(of: $0) } ?? [] }

    /// The caption track is shown once there is a caption, and while the text tool could add one.
    var showsCaptionTrack: Bool { hasSource && (tool == .text || !captions.isEmpty) }

    /// The row with a caption's text, size and color is shown for as long as the text tool is chosen, so that selecting
    /// a caption moves nothing in the window. Its controls wait for a caption to be selected.
    var showsCaptionRow: Bool { tool == .text && hasSource }

    /// The heights of the rows that come and go under the preview, in points: the caption row, and a track with its gap.
    static let captionRowHeight = 40.0
    static let trackHeight = 22.0
    static let trackGap = 3.0

    /// When a row under the preview comes or goes, makes the window taller or shorter by the row's height, so that the preview
    /// keeps its size. The window changes before the row is laid out, so the frame is never shown at a size between.
    func noteRowsUnderPreview() {
        let rows = [showsCaptionRow, showsCaptionTrack, showsZoomTrack]
        guard rows != rowsUnderPreview else { return }
        let heights = [Self.captionRowHeight, Self.trackHeight + Self.trackGap, Self.trackHeight + Self.trackGap]
        var change = 0.0
        for (index, height) in heights.enumerated() {
            let was = rowsUnderPreview.indices.contains(index) && rowsUnderPreview[index]
            if rows[index] != was { change += rows[index] ? height : -height }
        }
        rowsUnderPreview = rows
        changeWindowHeight(by: change)
    }

    /// Selects a caption along with those already selected, or takes it out of the selection, with the text tool.
    func toggleCaptionSelection(_ index: Int) {
        tool = .text
        perform(.toggleCaptionSelection(index))
    }

    /// Selects a caption with the text tool, and shows a frame it is drawn on.
    func selectCaption(_ index: Int) {
        guard captions.indices.contains(index) else { return }
        tool = .text
        perform(.selectCaption(index))
        if !captions[index].range.contains(playhead) {
            perform(.setPlayhead(captions[index].range.start))
        }
    }

    /// Adds a caption at `time`, or at the playhead, and gives its text the keyboard.
    func addCaption(at time: Time? = nil, x: Double? = nil, y: Double? = nil) {
        guard let editor = source?.editor else { return }
        setPlaying(false)
        tool = .text
        editor.addCaption(at: time, x: x, y: y)
        if let added = editor.project.captions.last, !added.range.contains(playhead) {
            perform(.setPlayhead(added.range.start))
        }
        captionTextFocus = .selectingAll
    }

    /// Selects a caption and gives its text the keyboard.
    func editCaptionText(_ index: Int, _ focus: CaptionTextFocus) {
        selectCaption(index)
        captionTextFocus = focus
    }

    /// Leaving the text tool leaves its caption.
    func textToolChanged(from old: EditTool) {
        if old == .text, tool != .text { perform(.selectCaption(nil)) }
        noteRowsUnderPreview()
    }

    /// What the delete key does to the selection, as the menu names it.
    var deleteLabel: String {
        if selectedZoom != nil { return "Delete Zoom Region" }
        if selectedCaption != nil { return selectedCaptions.count > 1 ? "Delete Captions" : "Delete Caption" }
        return selectedCut == nil ? "Delete Segment" : "Restore Cut"
    }

    var canDeleteSelection: Bool {
        selectedZoom != nil || selectedCaption != nil || selectedCut != nil || (selectedSegment != nil && segments.count > 1)
    }
}
