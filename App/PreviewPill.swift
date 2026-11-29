// ABOUTME: The pill in the preview's bottom left corner that says whether the source's frames or the encoded GIF's are on show.
// ABOUTME: A click asks for the other. It fades after its status changes, returns when the pointer moves, and says when the GIF is copied.

import SwiftUI

struct PreviewPill: View {
    private enum Status {
        case source
        case estimating
        case encoding
        case gif
    }

    let model: AppModel
    /// Changes each time the pointer moves over the preview.
    let pointerMoves: Int
    @State private var isShown = true
    /// Said in place of the status until the pill next fades or its status changes.
    @State private var notice: String?
    @State private var fades: Task<Void, Never>?

    /// How long the pill stays on show before it fades, and how long the fade takes.
    private static let linger = Duration.seconds(1.5)
    private static let fade = 2.0

    var body: some View {
        Button {
            model.wantsGIFPreview.toggle()
        } label: {
            Text(notice ?? label)
                .font(.callout.weight(.medium))
                .monospacedDigit()
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.black.opacity(0.6), in: Capsule())
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .opacity(isShown ? 1 : 0)
        .onAppear(perform: show)
        .onChange(of: status) {
            notice = nil
            show()
        }
        .onChange(of: model.copiedOutputs) {
            notice = "GIF copied to clipboard"
            show()
        }
        .onChange(of: pointerMoves) { show() }
        .help(model.wantsGIFPreview ? "Show the source's frames, which play without the GIF's rounded frame times" : "Show the encoded GIF, as the exported file plays")
    }

    /// Unasked, the encoding is made for the size readout. Asked for, it is waited for.
    private var status: Status {
        if model.showsGIFPreview { return .gif }
        let measure = model.outputMeasure
        if model.wantsGIFPreview, measure.encodingProgress != nil { return .encoding }
        return measure.isEstimating || measure.encodingProgress != nil ? .estimating : .source
    }

    private var label: String {
        switch status {
        case .gif: "GIF preview"
        case .source: "Source preview"
        case .estimating: "Source preview \u{00B7} estimating GIF size"
        case .encoding: "Source preview \u{00B7} encoding GIF \(Int(((model.outputMeasure.encodingProgress ?? 0) * 100).rounded(.down)))%"
        }
    }

    /// Brings the pill up, to fade after a moment. It stays while an encoding that was asked for runs, since that is waited for.
    private func show() {
        withAnimation(.easeOut(duration: 0.1)) { isShown = true }
        fades?.cancel()
        guard status != .encoding || notice != nil else { return }
        fades = Task {
            try? await Task.sleep(for: Self.linger)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: Self.fade)) { isShown = false }
            try? await Task.sleep(for: .seconds(Self.fade))
            guard !Task.isCancelled else { return }
            notice = nil
        }
    }
}
