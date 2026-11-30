// ABOUTME: Draws captions over a frame with Core Text: bold system text with an outline, wrapped and centered.
// ABOUTME: Every renderer in the adapters draws captions with this, so they look the same over any source.

import CoreGraphics
import CoreText
import Foundation
import MutoCore

/// Text is wrapped to this fraction of the frame's width.
private let widestLine = 0.9
/// The outline's width as a percentage of the text's size. Half of it lies outside the letters.
private let outlinePercent = 16.0

/// `frame` with each caption drawn over it, its text centered on the caption's position and moved to lie inside the frame.
public func drawCaptions(_ captions: [PlannedCaption], on frame: PixelBuffer) throws -> PixelBuffer {
    guard !captions.isEmpty else { return frame }
    var bytes = frame.bytes
    let size = frame.size
    let drawn = bytes.withUnsafeMutableBytes { storage -> Bool in
        guard let context = CGContext(
            data: storage.baseAddress, width: size.width, height: size.height, bitsPerComponent: 8,
            bytesPerRow: size.width * PixelBuffer.bytesPerPixel, space: sRGB(), bitmapInfo: rgbaBitmapInfo.rawValue
        ) else { return false }
        context.setLineJoin(.round)
        context.setShouldSmoothFonts(false)
        for caption in captions {
            draw(caption, in: context, size: size)
        }
        return true
    }
    guard drawn, let buffer = PixelBuffer(size: size, bytes: bytes) else { throw PixelConversionError.cannotCreateContext }
    return buffer
}

/// The rectangle a caption's text and outline are drawn within, in pixels from the top left of a frame of `size`.
public func captionBox(of caption: PlannedCaption, in size: PixelSize) -> PixelRect {
    let layout = CaptionLayout(caption, in: size)
    let outer = layout.rect.insetBy(dx: -layout.margin, dy: -layout.margin)
    return PixelRect(
        x: Int(outer.minX), y: Int(Double(size.height) - outer.maxY), width: Int(outer.width), height: Int(outer.height)
    )
}

private func draw(_ caption: PlannedCaption, in context: CGContext, size: PixelSize) {
    let layout = CaptionLayout(caption, in: size)
    for framesetter in [layout.outline, layout.letters] {
        CTFrameDraw(CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: layout.rect, transform: nil), nil), context)
    }
}

/// Where a caption's text goes in a frame, and the text itself, set once for its outline and once for its letters.
private struct CaptionLayout {
    /// The text's box, in Core Graphics coordinates, which count rows from the bottom.
    let rect: CGRect
    /// How far the outline reaches outside the letters. It stays inside the frame with them.
    let margin: Double
    let outline: CTFramesetter
    let letters: CTFramesetter

    init(_ caption: PlannedCaption, in size: PixelSize) {
        let width = Double(size.width)
        let height = Double(size.height)
        let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, caption.size * height, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, caption.size * height, nil)
        func color(_ color: CaptionColor) -> CGColor {
            CGColor(srgbRed: Double(color.red) / 255, green: Double(color.green) / 255, blue: Double(color.blue) / 255, alpha: 1)
        }
        outline = text(caption.text, font: font, extra: [
            kCTStrokeWidthAttributeName: outlinePercent as NSNumber, kCTStrokeColorAttributeName: color(caption.color.outline)
        ])
        letters = text(caption.text, font: font, extra: [kCTForegroundColorAttributeName: color(caption.color)])

        let fitted = CTFramesetterSuggestFrameSizeWithConstraints(
            letters, CFRange(), nil, CGSize(width: width * widestLine, height: .greatestFiniteMagnitude), nil
        )
        let box = CGSize(width: fitted.width.rounded(.up), height: fitted.height.rounded(.up))
        let margin = (caption.size * height * outlinePercent / 200).rounded(.up)
        /// The box's origin along one side of the frame: centered on `center`, moved inside the frame, on a whole pixel.
        func origin(center: Double, length: Double, within side: Double) -> Double {
            min(max(center - length / 2, margin), max(margin, side - length - margin)).rounded()
        }
        // A caption's position counts rows from the top.
        rect = CGRect(
            x: origin(center: caption.x * width, length: box.width, within: width),
            y: origin(center: (1 - caption.y) * height, length: box.height, within: height),
            width: box.width, height: box.height
        )
        self.margin = margin
    }
}

/// The text set in `font`, its lines centered, with `extra` attributes.
private func text(_ string: String, font: CTFont, extra: [CFString: Any]) -> CTFramesetter {
    var alignment = CTTextAlignment.center
    let paragraph = withUnsafePointer(to: &alignment) { pointer in
        CTParagraphStyleCreate(
            [CTParagraphStyleSetting(spec: .alignment, valueSize: MemoryLayout<CTTextAlignment>.size, value: pointer)], 1
        )
    }
    var attributes: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTParagraphStyleAttributeName as String): paragraph
    ]
    for (name, value) in extra {
        attributes[NSAttributedString.Key(name as String)] = value
    }
    return CTFramesetterCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
}
