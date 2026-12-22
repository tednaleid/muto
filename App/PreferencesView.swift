// ABOUTME: The Settings window: how the preview shows the output, how a new edit starts, and whether subtitles are offered.
// ABOUTME: Each control writes one of the kept preferences; nothing here changes the edit that is open.

import MutoCore
import SwiftUI

struct PreferencesView: View {
    let model: AppModel
    @AppStorage(Preferences.Key.offersSubtitles) private var offersSubtitles = Preferences.Initial.offersSubtitles
    @AppStorage(Preferences.Key.frameRate) private var frameRate = Preferences.Initial.frameRate
    @AppStorage(Preferences.Key.quality) private var quality = Preferences.Initial.quality
    @AppStorage(Preferences.Key.loop) private var loop = Preferences.Initial.loop
    @AppStorage(Preferences.Key.captionSize) private var captionSize = Preferences.Initial.captionSize
    @AppStorage(Preferences.Key.captionColor) private var captionColor = Preferences.Initial.captionColor
    @AppStorage(Preferences.Key.captionHeight) private var captionHeight = Preferences.Initial.captionHeight
    @AppStorage(Preferences.Key.fetchSize) private var fetchSize = Preferences.Initial.fetchSize

    /// Where a caption's center lies down the frame, as a fraction of its height.
    private static let heights = [("Top", 0.1), ("Middle", 0.5), ("Bottom", Preferences.Initial.captionHeight)]

    var body: some View {
        Form {
            Section("Preview") {
                Toggle("Enlarge the output to fill the window", isOn: Binding(get: { model.previewEnlarges }, set: { model.previewEnlarges = $0 }))
            }
            Section("Defaults") {
                Picker("Frame rate", selection: $frameRate) {
                    Text("Match source").tag(Preferences.Initial.frameRate)
                    Divider()
                    ForEach(SettingsPanel.rates, id: \.self) { rate in
                        Text("\(rate.formatted(.number.precision(.fractionLength(0...2)))) fps").tag(rate)
                    }
                }
                LabeledContent("Quality") {
                    HStack(spacing: 8) {
                        Slider(value: Binding(get: { Double(quality) }, set: { quality = Int($0.rounded()) }), in: 1...100)
                            .frame(width: 160)
                        Text("\(quality)")
                            .monospacedDigit()
                            .frame(width: 28, alignment: .trailing)
                    }
                }
                Picker("Loop", selection: $loop) {
                    Text("Forever").tag(LoopMode.forever.rawValue)
                    Text("None").tag(LoopMode.none.rawValue)
                    Text("Palindrome").tag(LoopMode.palindrome.rawValue)
                }
            }
            Section("Caption defaults") {
                LabeledContent("Size") {
                    HStack(spacing: 8) {
                        Slider(value: $captionSize, in: CaptionBar.sizes)
                            .frame(width: 160)
                        // A caption's size is its text's height as a share of the frame's, so it is the same at any output size.
                        Text("\(Int((captionSize * 100).rounded()))% of frame height")
                            .monospacedDigit()
                            .frame(width: 130, alignment: .trailing)
                    }
                }
                Picker("Color", selection: $captionColor) {
                    ForEach(CaptionBar.colors, id: \.1) { name, hex in
                        Text(name).tag(hex)
                    }
                }
                Picker("Position", selection: $captionHeight) {
                    ForEach(Self.heights, id: \.1) { name, height in
                        Text(name).tag(height)
                    }
                }
            }
            Section("Subtitles") {
                Toggle("Offer to import subtitles found beside a video", isOn: $offersSubtitles)
            }
            Section {
                Picker("Largest size", selection: $fetchSize) {
                    ForEach(FetchSize.allCases, id: \.self) { size in
                        Text(size.name).tag(size)
                    }
                }
            } header: {
                Text("YouTube videos")
            } footer: {
                Text("A larger size helps when you crop closely. 4K can take 200 MB for each minute, and other apps may not open videos above 1080p.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        // The window is as tall as the form, so there is nothing to scroll to.
        .scrollIndicators(.never)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}
