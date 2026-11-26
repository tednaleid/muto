// ABOUTME: The speaker button in the transport row: a click turns the source's sound off or on, and an upright volume slider shows above it on hover.
// ABOUTME: The slider is drawn over whatever is above the button, so the transport row keeps its layout.

import AppKit
import SwiftUI

struct SoundControl: View {
    let model: AppModel
    @State private var hoversButton = false
    @State private var hoversSlider = false
    @State private var showsSlider = false
    @State private var hides: Task<Void, Never>?

    /// How long the slider stays after the pointer leaves, which is long enough to move from the button to the slider.
    private static let linger = Duration.seconds(0.35)
    private static let sliderLength = 84.0
    private static let sliderPadding = 10.0
    /// The space between the button and the slider above it.
    private static let sliderGap = 4.0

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
                UprightSlider(value: Binding(get: { model.soundIsOn ? model.soundVolume : 0 }, set: { setVolume($0) }))
                    .frame(width: 20, height: Self.sliderLength)
                    .padding(.horizontal, 4)
                    .padding(.vertical, Self.sliderPadding)
                    .background(.regularMaterial, in: Capsule())
                    .accessibilityLabel("Volume")
                    // Straight above the button, clear of it.
                    .offset(y: -(Self.sliderLength + 2 * Self.sliderPadding + Self.sliderGap))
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
            // A drag of the slider may take the pointer off it; it stays until the button is let go.
            repeat {
                try? await Task.sleep(for: Self.linger)
            } while !Task.isCancelled && NSEvent.pressedMouseButtons != 0
            guard !Task.isCancelled else { return }
            showsSlider = false
        }
    }
}

/// A slider from 0 to 1 that runs upward. AppKit's, since SwiftUI's runs only sideways and does not follow the pointer when turned.
private struct UprightSlider: NSViewRepresentable {
    @Binding var value: Double

    func makeCoordinator() -> Coordinator {
        Coordinator(value: $value)
    }

    func makeNSView(context: Context) -> NSSlider {
        let slider = NSSlider(value: value, minValue: 0, maxValue: 1, target: context.coordinator, action: #selector(Coordinator.changed))
        slider.isVertical = true
        slider.controlSize = .small
        slider.isContinuous = true
        return slider
    }

    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.value = $value
        if slider.doubleValue != value { slider.doubleValue = value }
    }

    @MainActor
    final class Coordinator: NSObject {
        var value: Binding<Double>

        init(value: Binding<Double>) {
            self.value = value
        }

        @objc func changed(_ slider: NSSlider) {
            value.wrappedValue = slider.doubleValue
        }
    }
}
