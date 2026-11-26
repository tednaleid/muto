// ABOUTME: The text tool's part of the window's state: which captions there are, which is selected, and adding one.
// ABOUTME: Every change is made by the editor; this only chooses the tool and shows the caption being worked on.

import MutoCore

extension AppModel {
    var captions: [Caption] { project?.captions ?? [] }

    /// The captions as they are drawn, in the project's order.
    var drawnCaptions: [PlannedCaption] { project.map { plannedCaptions(of: $0) } ?? [] }

    /// The caption track is shown once there is a caption, and while the text tool could add one.
    var showsCaptionTrack: Bool { hasSource && (tool == .text || !captions.isEmpty) }

    /// What a place, size or colour chosen now is set for.
    var captionScope: CaptionScope? {
        captionsShareEdits ? .all : selectedCaption.map(CaptionScope.caption)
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
        focusesCaptionText = true
    }

    /// Leaving the text tool leaves its caption.
    func textToolChanged(from old: EditTool) {
        guard old == .text, tool != .text else { return }
        perform(.selectCaption(nil))
        captionsShareEdits = false
    }

    /// What the delete key does to the selection, as the menu names it.
    var deleteLabel: String {
        if selectedCaption != nil { return "Delete Caption" }
        return selectedCut == nil ? "Delete Segment" : "Restore Cut"
    }

    var canDeleteSelection: Bool {
        selectedCaption != nil || selectedCut != nil || (selectedSegment != nil && segments.count > 1)
    }
}
