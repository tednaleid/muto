// ABOUTME: The speaker button in the transport row: a click turns the source's sound off or on, and a volume slider shows over it on hover.
// ABOUTME: The slider is drawn over the row above, so the transport row keeps its layout.

import SwiftUI

struct SoundControl: View {
    let model: AppModel
    @State private var hoversButton = false
    @State private var hoversSlider = false
    @State private var showsSlider = false
    @State private var hides: Task<Void, Never>?

    /// How long the slider stays after the pointer leaves, which is long enough to move from the button to the slider.
    private static let linger = Duration.seconds(0.35)

    var body: some View {
        Button {
            model.soundIsOn.toggle()
        } label: {
            Image(systemName: symbol)
                .frame(width: 18)
        }
        .accessibilityLabel(model.soundIsOn ? "Turn Sound Off" : "Turn Sound On")
        .help(model.soundIsOn ? "Turn sound off" : "Turn sound on")
        .onHover { hovers in
            hoversButton = hovers
            hoverChanged()
        }
        .overlay(alignment: .top) {
            if showsSlider {
                Slider(value: Binding(get: { model.soundIsOn ? model.soundVolume : 0 }, set: setVolume), in: 0...1)
                    .controlSize(.small)
                    .frame(width: 96)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
                    .fixedSize()
                    .accessibilityLabel("Volume")
                    // Above the button, starting at its left edge.
                    .alignmentGuide(.top) { $0[.bottom] + 4 }
                    .alignmentGuide(HorizontalAlignment.center) { $0[.leading] + 14 }
                    .onHover { hovers in
                        hoversSlider = hovers
                        hoverChanged()
                    }
            }
        }
    }

    private var symbol: String {
        guard model.soundIsOn, model.soundVolume > 0 else { return "speaker.slash.fill" }
        return model.soundVolume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"
    }

    /// Moving the slider turns the sound on, since a volume is being asked for.
    private func setVolume(_ volume: Double) {
        model.soundVolume = volume
        if !model.soundIsOn { model.soundIsOn = true }
    }

    private func hoverChanged() {
        hides?.cancel()
        if hoversButton || hoversSlider {
            showsSlider = true
            return
        }
        hides = Task {
            try? await Task.sleep(for: Self.linger)
            guard !Task.isCancelled else { return }
            showsSlider = false
        }
    }
}
