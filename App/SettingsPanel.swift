// ABOUTME: The settings panel: the size and frame rate of the output, floating over the preview.
// ABOUTME: It reads the model and forwards each change as an editor action.

import MutoCore
import SwiftUI

struct SettingsPanel: View {
    private enum Field {
        case width
        case height
    }

    let model: AppModel
    @FocusState private var focused: Field?

    private static let scales = [1, 0.75, 0.5, 1.0 / 3, 0.25]
    private static let rates: [Double] = [50, 30, 25, 24, 20, 15, 12, 10, 8, 5]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow {
                Text("Size")
                HStack(spacing: 6) {
                    sizeField(.width)
                    Text("\u{00D7}")
                        .foregroundStyle(.secondary)
                    sizeField(.height)
                    scaleMenu
                }
            }
            GridRow {
                Text("Frame rate")
                ratePicker
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .onChange(of: focused) { model.isTyping = focused != nil }
        .onDisappear { model.isTyping = false }
    }

    private func sizeField(_ field: Field) -> some View {
        let value = Binding<Int>(
            get: {
                let size = model.outputSize ?? PixelSize(width: 0, height: 0)
                return field == .width ? size.width : size.height
            },
            set: { model.perform(field == .width ? .setOutputWidth($0) : .setOutputHeight($0)) }
        )
        return TextField(field == .width ? "Width" : "Height", value: value, format: .number.grouping(.never))
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(width: 58)
            .focused($focused, equals: field)
            .onSubmit { focused = nil }
    }

    /// The output's width as a share of the source's, with the common shares to choose from.
    private var scaleMenu: some View {
        let percent = (model.outputSize?.width).flatMap { width in
            model.sourceSize.map { Int((Double(width) / Double(max($0.width, 1)) * 100).rounded()) }
        } ?? 100
        return Menu("\(percent)%") {
            ForEach(Self.scales, id: \.self) { scale in
                Button("\(Int((scale * 100).rounded()))%") { model.perform(.setOutputScale(scale)) }
            }
        }
        .monospacedDigit()
        .fixedSize()
    }

    /// Nil stands for the source's default: its own frames for a GIF, or a rate worked out from the video's.
    private var ratePicker: some View {
        let chosen: Double? = if case .fixed(let rate) = model.project?.fps { rate } else { nil }
        let selection = Binding<Double?>(
            get: { chosen },
            set: { model.perform(.setFrameRate($0.map(FrameRate.fixed))) }
        )
        let rates = (Self.rates + [chosen].compactMap { $0 }.filter { !Self.rates.contains($0) }).sorted(by: >)
        return Picker("Frame rate", selection: selection) {
            Text(model.defaultFrameRateLabel).tag(Double?.none)
            Divider()
            ForEach(rates, id: \.self) { rate in
                Text("\(rate.formatted(.number.precision(.fractionLength(0...2)))) fps").tag(Double?.some(rate))
            }
        }
        .labelsHidden()
        .fixedSize()
    }
}
