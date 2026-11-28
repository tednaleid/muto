// ABOUTME: The exact preview: the viewer shows the frames of the encoded output in place of the draft's source frames.
// ABOUTME: It is on show only while it is wanted and the output of the project as it is now has been encoded.

import Foundation
import MutoAdapters
import MutoCore

/// An encoded output as a source of frames, with the project and the plan it was made from.
struct ExactOutput {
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
    var shownExactOutput: ExactOutput? {
        guard tool != .crop, let exactOutput, exactOutput.project == project else { return nil }
        return exactOutput
    }

    var showsExactPreview: Bool { shownExactOutput != nil }

    /// Takes up the encoded output of the project as it is now when the exact preview is wanted, and lets go of any other.
    /// A preview that changes from draft to exact, or back, is shown again.
    func updateExactOutput() {
        let showed = showsExactPreview
        if wantsExactPreview, let project {
            outputMeasure.requireEncoded()
            if exactOutput?.project != project {
                exactOutput = nil
                if let data = outputMeasure.encodedOutput(of: project), let plan = try? plan(), !plan.frames.isEmpty {
                    exactOutput = try? ExactOutput(project: project, plan: plan, data: data)
                }
            }
        } else {
            exactOutput = nil
        }
        guard showsExactPreview != showed else { return }
        if isPlaying { setPlaying(true) } else { refreshPreview() }
    }
}
