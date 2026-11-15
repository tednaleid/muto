// ABOUTME: The window's layout: preview, a transport row, and the timeline bar.
// ABOUTME: It reads the model and forwards user input as editor actions.

import MutoCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            preview
            transport
            TimelineBar(model: model)
                .frame(height: 44)
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            if let message = model.errorMessage {
                Text(message)
                    .foregroundStyle(.red)
                    .padding(.bottom, 8)
            }
        }
        .frame(minWidth: 640, minHeight: 440)
        .background(Color(white: 0.11))
        .preferredColorScheme(.dark)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            model.openReportingErrors(url)
            return true
        }
    }

    private var preview: some View {
        ZStack {
            Color.black
            if let image = model.previewImage {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else if !model.hasSource {
                Text("Drop a video here, or press ⌘O")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var transport: some View {
        HStack(spacing: 12) {
            Button {
                model.setPlaying(!model.isPlaying)
            } label: {
                Image(systemName: model.isPlaying ? "pause.fill" : "play.fill")
                    .frame(width: 16)
            }
            .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
            .disabled(!model.hasSource)

            Text("\(timecode(model.playhead)) / \(timecode(model.duration))")
                .monospacedDigit()
            Spacer()
            Text(keptSummary)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            if let progress = model.exportProgress {
                ProgressView(value: progress)
                    .frame(width: 80)
            }
            Button("Export…") { model.chooseExportDestination() }
                .buttonStyle(.borderedProminent)
                .disabled(!model.hasSource || model.exportProgress != nil)
        }
        .padding(12)
    }

    private var keptSummary: String {
        let kept = model.segments.reduce(0) { $0 + $1.duration.seconds }
        return model.hasSource ? String(format: "keeps %.2f s", kept) : ""
    }

    private func timecode(_ time: Time) -> String {
        let minutes = Int(time.seconds) / 60
        return String(format: "%d:%05.2f", minutes, time.seconds - Double(minutes * 60))
    }
}
