// ABOUTME: The Playback menu's shuttle items: J plays backward, K stops or plays, and L plays forward.
// ABOUTME: Also how a speed other than the output's own is written beside the transport.

import MutoCore
import SwiftUI

struct ShuttleCommands: View {
    let model: AppModel

    var body: some View {
        Button("Play Backward") { model.pressShuttle(.backward) }
            .keyboardShortcut("j", modifiers: [])
            .disabled(model.isTyping || !model.hasSource)
        Button(model.isPlaying ? "Stop" : "Play") { model.pressShuttle(.pause) }
            .keyboardShortcut("k", modifiers: [])
            .disabled(model.isTyping || !model.hasSource)
        Button("Play Forward") { model.pressShuttle(.forward) }
            .keyboardShortcut("l", modifiers: [])
            .disabled(model.isTyping || !model.hasSource)
    }

    /// What to say of playback at `rate`, as in "2\u{00D7}" or "Backward 2\u{00D7}". Nil for the output's own speed forward, and for no playback.
    static func label(for rate: Double) -> String? {
        guard rate != 0, rate != 1 else { return nil }
        let speed = abs(rate) == 1 ? "" : "\(Int(abs(rate)))\u{00D7}"
        return rate > 0 ? speed : speed.isEmpty ? "Backward" : "Backward \(speed)"
    }
}
