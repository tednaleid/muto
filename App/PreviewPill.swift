// ABOUTME: The pill in the preview's corner that says whether the source's frames or the encoded GIF's are on show.
// ABOUTME: A click asks for the other; the GIF's frames come on when the output has been encoded.

import SwiftUI

struct PreviewPill: View {
    let model: AppModel

    var body: some View {
        Button {
            model.wantsExactPreview.toggle()
        } label: {
            Text(label)
                .font(.callout.weight(.medium))
                .monospacedDigit()
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.black.opacity(0.6), in: Capsule())
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .help(model.wantsExactPreview ? "Show the source's frames, which play without the GIF's rounded frame times" : "Show the encoded GIF, as the exported file plays")
    }

    private var label: String {
        if model.showsExactPreview { return "GIF preview" }
        guard let progress = model.outputMeasure.encodingProgress else { return "Source preview" }
        // Unasked, the encoding is made for the size readout. Asked for, it is waited for, and how far it has got is worth showing.
        guard model.wantsExactPreview else { return "Source preview \u{00B7} estimating GIF size" }
        return "Source preview \u{00B7} encoding GIF \(Int((progress * 100).rounded(.down)))%"
    }
}
