// ABOUTME: The export use case: pulls each planned frame through a renderer and into an encoder.
// ABOUTME: One frame is held at a time, so memory does not grow with the length of the plan.

import Foundation

public func export(
    _ plan: RenderPlan,
    quality: Int,
    renderer: any FrameRenderer,
    encoder: any Encoder,
    to output: URL,
    progress: (_ framesDone: Int, _ frameCount: Int) -> Void = { _, _ in }
) async throws {
    let settings = EncodeSettings(
        size: plan.outputSize, frameCount: plan.frames.count, loopsForever: plan.loopsForever, quality: quality
    )
    var session = try encoder.makeSession(settings: settings, output: output)
    for (index, planned) in plan.frames.enumerated() {
        try Task.checkCancellation()
        let frame = try await renderer.frame(at: planned.sourceTime, size: plan.outputSize)
        try session.append(frame, delay: planned.delay)
        progress(index + 1, plan.frames.count)
    }
    try session.finish()
}
