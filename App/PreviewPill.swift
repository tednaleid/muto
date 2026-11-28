// ABOUTME: The pill in the preview's corner that says whether the draft or the encoded output is on show.
// ABOUTME: A click asks for the other one; the exact preview comes on when the output has been encoded.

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
        .help(model.wantsExactPreview ? "Show the draft, which plays without the output's rounded frame times" : "Show the encoded output, as the exported file plays")
    }

    private var label: String {
        if model.showsExactPreview { return "Exact preview" }
        guard let progress = model.outputMeasure.encodingProgress else { return "Draft preview" }
        // The encoding is waited for only when the exact preview has been asked for, and then how far it has got is worth showing.
        guard model.wantsExactPreview else { return "Draft preview \u{00B7} encoding\u{2026}" }
        return "Draft preview \u{00B7} encoding \(Int((progress * 100).rounded(.down)))%"
    }
}
