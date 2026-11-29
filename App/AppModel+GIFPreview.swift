// ABOUTME: The GIF preview: the viewer shows the frames of the encoded output in place of the source's frames.
// ABOUTME: It is on show only while it is wanted and the output of the project as it is now has been encoded.

import Foundation
import MutoAdapters
import MutoCore

/// An encoded output as a source of frames, with the project and the plan it was made from.
struct GIFOutput {
    let project: Project
    let plan: RenderPlan
    let renderer: ImageIOGIFFrameRenderer
    private let schedule: PlaybackSchedule

    init(project: Project, plan: RenderPlan, data: Data) throws {
        self.project = project
        self.plan = plan
        renderer = try ImageIOGIFFrameRenderer(data: data)
        schedule = PlaybackSchedule(plan)
    }

    /// When the frame the plan has for a source time comes on in the output.
    func outputTime(forSourceTime time: Time) -> Time {
        schedule.start(of: plan.frameIndex(forSourceTime: time))
    }
}

extension AppModel {
    /// The encoded output, when the preview shows it. The crop tool shows the whole source frame, which no output has.
    var shownGIFOutput: GIFOutput? {
        guard tool != .crop, let gifOutput, gifOutput.project == project else { return nil }
        return gifOutput
    }

    var showsGIFPreview: Bool { shownGIFOutput != nil }

    /// Takes up the encoded output of the project as it is now when the GIF preview is wanted, and lets go of any other.
    /// A preview that changes from the source's frames to the GIF's, or back, is shown again.
    func updateGIFOutput() {
        let showed = showsGIFPreview
        if wantsGIFPreview, let project {
            // Each step of a drag is a project of its own; the encoding waits for the edit to settle, as the measure does.
            outputMeasure.requireEncoded(after: OutputMeasure.delay)
            if gifOutput?.project != project {
                gifOutput = nil
                if let data = outputMeasure.encodedOutput(of: project), let plan = try? plan(), !plan.frames.isEmpty {
                    gifOutput = try? GIFOutput(project: project, plan: plan, data: data)
                }
            }
        } else {
            gifOutput = nil
        }
        guard showsGIFPreview != showed else { return }
        if isPlaying { setPlaying(true) } else { refreshPreview() }
    }
}
