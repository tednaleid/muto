// ABOUTME: Draws captions over a frame with Core Text: bold system text with a black outline, wrapped and centred.
// ABOUTME: Every renderer in the adapters draws captions with this, so they look the same over any source.

import CoreGraphics
import CoreText
import Foundation
import MutoCore

/// Text is wrapped to this fraction of the frame's width.
private let widestLine = 0.9
/// The outline's width as a percentage of the text's size. Half of it lies outside the letters.
private let outlinePercent = 16.0

/// `frame` with each caption drawn over it, its text centred on the caption's position and moved to lie inside the frame.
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

private func draw(_ caption: PlannedCaption, in context: CGContext, size: PixelSize) {
    let width = Double(size.width)
    let height = Double(size.height)
    let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, caption.size * height, nil)
        ?? CTFontCreateWithName("Helvetica-Bold" as CFString, caption.size * height, nil)
    let fill = CGColor(
        srgbRed: Double(caption.color.red) / 255, green: Double(caption.color.green) / 255, blue: Double(caption.color.blue) / 255, alpha: 1
    )
    let outline = text(caption.text, font: font, extra: [
        kCTStrokeWidthAttributeName: outlinePercent as NSNumber, kCTStrokeColorAttributeName: CGColor(gray: 0, alpha: 1)
    ])
    let letters = text(caption.text, font: font, extra: [kCTForegroundColorAttributeName: fill])

    let fitted = CTFramesetterSuggestFrameSizeWithConstraints(
        letters, CFRange(), nil, CGSize(width: width * widestLine, height: .greatestFiniteMagnitude), nil
    )
    let box = CGSize(width: fitted.width.rounded(.up), height: fitted.height.rounded(.up))
    // The outline reaches this far outside the letters, and stays inside the frame with them.
    let margin = (caption.size * height * outlinePercent / 200).rounded(.up)
    /// The box's origin along one side of the frame: centred on `centre`, moved inside the frame, on a whole pixel.
    func origin(centre: Double, length: Double, within side: Double) -> Double {
        min(max(centre - length / 2, margin), max(margin, side - length - margin)).rounded()
    }
    // Core Graphics counts rows from the bottom; a caption's position counts from the top.
    let rect = CGRect(
        x: origin(centre: caption.x * width, length: box.width, within: width),
        y: origin(centre: (1 - caption.y) * height, length: box.height, within: height),
        width: box.width, height: box.height
    )
    for framesetter in [outline, letters] {
        CTFrameDraw(CTFramesetterCreateFrame(framesetter, CFRange(), CGPath(rect: rect, transform: nil), nil), context)
    }
}

/// The text set in `font`, its lines centred, with `extra` attributes.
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
