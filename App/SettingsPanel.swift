// ABOUTME: The settings panel: the size, frame rate, speed, loop mode and quality of the output, floating over the preview.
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
    /// The field being typed in and its text. The output changes when the field gives up the keyboard, not on each key.
    @State private var draftField: Field?
    @State private var draft = ""

    /// The space between the edge of a bordered field and its text.
    private static let fieldTextInset = 6.0
    private static let largestThumbnail = CGSize(width: 96, height: 54)
    private static let scales = [1, 0.75, 0.5, 1.0 / 3, 0.25]
    static let rates: [Double] = [50, 30, 25, 24, 20, 15, 12, 10, 8, 5]
    private static let speeds: [Double] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            settings
            Divider()
            footer
        }
        .fixedSize()
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .onChange(of: focused) { old, new in
            if let old, old == draftField { commitDraft(of: old) }
            draftField = new
            draft = new.map { String(size(of: $0)) } ?? ""
            model.setTyping(new != nil, in: .settings)
        }
        .onDisappear { model.setTyping(false, in: .settings) }
    }

    /// A thumbnail of the output, which is dragged out of the window to put the GIF somewhere else, the output's size,
    /// and a button that copies the GIF.
    private var footer: some View {
        HStack(spacing: 10) {
            if let frame = model.previewFrame {
                // An exact size: the panel does not make room for a view that is only given the most it may take.
                let thumbnailWidth = min(Self.largestThumbnail.width, Self.largestThumbnail.height * frame.aspectRatio)
                PreviewFrameView(frame: frame)
                    .frame(width: thumbnailWidth, height: thumbnailWidth / frame.aspectRatio)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .contentShape(Rectangle())
                    .onDrag { model.outputItemProvider() }
                    .help("Drag the GIF to a folder or another app")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(model.measureSummary)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                Button("Copy GIF to Clipboard") { model.copyOutput() }
                    .disabled(model.exportProgress != nil)
            }
        }
    }

    private var settings: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
            GridRow(alignment: .firstTextBaseline) {
                Text("Size")
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    sizeField(.width)
                    Image(systemName: "multiply")
                        .font(.caption.weight(.semibold))
                        .accessibilityLabel("by")
                    sizeField(.height)
                    scaleMenu
                }
            }
            GridRow {
                Text("Frame rate")
                ratePicker
            }
            GridRow {
                Text("Speed")
                speedPicker
            }
            GridRow {
                Text("Loop")
                loopPicker
            }
            GridRow {
                Text("Quality")
                qualitySlider
            }
        }
    }

    /// A field for one side of the output, with the same side of the source under it, lined up with the field's text.
    private func sizeField(_ field: Field) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            sizeTextField(field)
            if let source = model.frameSize {
                Text(String(field == .width ? source.width : source.height))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize()
                    .padding(.trailing, Self.fieldTextInset)
            }
        }
    }

    private func sizeTextField(_ field: Field) -> some View {
        let text = Binding<String>(
            get: { draftField == field ? draft : String(size(of: field)) },
            set: { draft = $0.filter(\.isWholeNumber) }
        )
        return TextField(field == .width ? "Width" : "Height", text: text)
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(width: 58)
            .focused($focused, equals: field)
            .onSubmit { focused = nil }
    }

    private func size(of field: Field) -> Int {
        let size = model.outputSize ?? PixelSize(width: 0, height: 0)
        return field == .width ? size.width : size.height
    }

    /// Sets the output's size from what was typed. Text that is unchanged, or not a number, changes nothing.
    private func commitDraft(of field: Field) {
        guard let value = Int(draft), value != size(of: field) else { return }
        model.perform(field == .width ? .setOutputWidth(value) : .setOutputHeight(value))
    }

    /// The output's width as a share of the source's, with the common shares to choose from.
    private var scaleMenu: some View {
        let percent = (model.outputSize?.width).flatMap { width in
            model.frameSize.map { Int((Double(width) / Double(max($0.width, 1)) * 100).rounded()) }
        } ?? 100
        return Menu("\(percent)%") {
            ForEach(Self.scales, id: \.self) { scale in
                Button(scaleLabel(scale)) { model.perform(.setOutputScale(scale)) }
            }
        }
        .monospacedDigit()
        .fixedSize()
    }

    /// The speed, with the length of the output it gives.
    private var speedPicker: some View {
        let chosen = model.project?.speed ?? 1
        let selection = Binding<Double>(get: { chosen }, set: { model.perform(.setSpeed($0)) })
        let speeds = (Self.speeds + (Self.speeds.contains(chosen) ? [] : [chosen])).sorted()
        return HStack(spacing: 8) {
            Picker("Speed", selection: selection) {
                ForEach(speeds, id: \.self) { speed in
                    Text("\(speed.formatted(.number.precision(.fractionLength(0...2))))\u{00D7}").tag(speed)
                }
            }
            .labelsHidden()
            .fixedSize()
            if let duration = model.outputDuration {
                Text(String(format: "%.2fs", duration.seconds))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private var loopPicker: some View {
        let selection = Binding<LoopMode>(
            get: { model.project?.loop ?? .forever },
            set: { model.perform(.setLoop($0)) }
        )
        return Picker("Loop", selection: selection) {
            Text("Forever").tag(LoopMode.forever)
            Text("None").tag(LoopMode.none)
            Text("Palindrome").tag(LoopMode.palindrome)
        }
        .labelsHidden()
        .fixedSize()
    }

    /// One drag of the slider is one undo step.
    private var qualitySlider: some View {
        let quality = model.project?.quality ?? 90
        let value = Binding<Double>(
            get: { Double(quality) },
            set: { model.perform(.setQuality(Int($0.rounded()))) }
        )
        return HStack(spacing: 8) {
            Slider(value: value, in: 1...100) { editing in
                if editing { model.beginGesture() } else { model.endGesture() }
            }
            .frame(width: 130)
            Text("\(quality)")
                .monospacedDigit()
                .frame(width: 28, alignment: .trailing)
        }
    }

    /// A share of the source's size with the size it gives, as in "50% \u{00B7} 960 \u{00D7} 480".
    private func scaleLabel(_ scale: Double) -> String {
        let percent = "\(Int((scale * 100).rounded()))%"
        guard let source = model.frameSize else { return percent }
        func scaled(_ length: Int) -> Int { max(1, Int((Double(length) * scale).rounded())) }
        return "\(percent) \u{00B7} \(Self.dimensions(PixelSize(width: scaled(source.width), height: scaled(source.height))))"
    }

    private static func dimensions(_ size: PixelSize) -> String {
        "\(size.width) \u{00D7} \(size.height)"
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
