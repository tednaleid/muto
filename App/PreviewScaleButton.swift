// ABOUTME: The pill on the preview that gives the scale the output is shown at, as a percentage.
// ABOUTME: A click on it switches between showing the output at full size and enlarging it to fill the window.

import SwiftUI

struct PreviewScaleButton: View {
    let model: AppModel
    let percent: Int

    var body: some View {
        Button {
            model.previewEnlarges.toggle()
        } label: {
            Text("\(percent)%")
                .font(.body.weight(.medium))
                .monospacedDigit()
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.black.opacity(0.6), in: Capsule())
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .help(model.previewEnlarges ? "Show at full size" : "Enlarge to fill the window")
    }
}
