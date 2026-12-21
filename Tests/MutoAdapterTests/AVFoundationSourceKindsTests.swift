// ABOUTME: Contract tests for videos the plain ones do not cover: one cut short, one recorded on its side, and one in HDR.
// ABOUTME: Each asserts what only the real decoder can tell: where reading stops, which way up the frame is, how bright it comes out.

import AVFoundation
import Foundation
import MutoAdapters
import MutoCore
import Testing
import VideoToolbox

/// A BGRA buffer whose pixel at a column and row has the red, green and blue that `color` gives.
private func pixelBuffer(width: Int, height: Int, color: (Int, Int) -> [UInt8]) throws -> CVPixelBuffer {
    var created: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &created)
    let buffer = try #require(created)
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    let base = try #require(CVPixelBufferGetBaseAddress(buffer)).assumingMemoryBound(to: UInt8.self)
    let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
    for row in 0..<height {
        for column in 0..<width {
            let channels = color(column, row)
            let pixel = base + row * rowBytes + column * 4
            pixel[0] = channels[2]
            pixel[1] = channels[1]
            pixel[2] = channels[0]
            pixel[3] = 255
        }
    }
    return buffer
}

/// A 10-bit buffer of one gray, at `level` of the way from black to white in the video's own signal.
private func grayTenBitPixelBuffer(width: Int, height: Int, level: Double) throws -> CVPixelBuffer {
    var created: CVPixelBuffer?
    let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange, attributes, &created)
    let buffer = try #require(created)
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    // Video range in 10 bits runs from 64 to 940 for brightness, with 512 for no color; the values sit in the high bits of 16.
    let brightness = UInt16(64 + level * 876) << 6
    let noColor = UInt16(512) << 6
    for (plane, value) in [(0, brightness), (1, noColor)] {
        let base = try #require(CVPixelBufferGetBaseAddressOfPlane(buffer, plane))
        let rowBytes = CVPixelBufferGetBytesPerRowOfPlane(buffer, plane)
        for row in 0..<CVPixelBufferGetHeightOfPlane(buffer, plane) {
            let values = (base + row * rowBytes).assumingMemoryBound(to: UInt16.self)
            for index in 0..<(rowBytes / 2) { values[index] = value }
        }
    }
    return buffer
}

/// The red, green and blue of the pixel at a place given as fractions of the frame.
private func pixel(_ buffer: PixelBuffer, x: Double, y: Double) -> [Int] {
    let column = min(Int(x * Double(buffer.size.width)), buffer.size.width - 1)
    let row = min(Int(y * Double(buffer.size.height)), buffer.size.height - 1)
    let offset = (row * buffer.size.width + column) * 4
    return (0..<3).map { Int(buffer.bytes[offset + $0]) }
}

private let tenth = CMTime(value: 1, timescale: 10)

/// Writes a video of one mid gray frame in HLG, 10 bits deep.
private func writeHDRVideo() async throws -> URL {
    let fixture = VideoFixture(codec: .hevc, moreSettings: [
        AVVideoColorPropertiesKey: [
            AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_2020,
            AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_2100_HLG,
            AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_2020
        ],
        AVVideoCompressionPropertiesKey: [AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel as String]
    ])
    return try await fixture.write([(try grayTenBitPixelBuffer(width: 64, height: 48, level: 0.5), .zero)], end: tenth)
}

@Suite("AVFoundation sources of other kinds")
struct AVFoundationSourceKindsTests {
    @Test("a video cut short gives its frames up to the cut, and a sequential reader then says where it stopped")
    func cutShort() async throws {
        // Frames of noise, so that each takes many bytes and the cut falls well inside them.
        var seed: UInt32 = 1
        func noise() -> UInt8 {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return UInt8(seed >> 24)
        }
        let frames = try (0..<60).map { index in
            (pixels: try pixelBuffer(width: 64, height: 48) { _, _ in [noise(), noise(), noise()] }, start: CMTimeMultiply(tenth, multiplier: Int32(index)))
        }
        let url = try await VideoFixture(headerFirst: true).write(frames, end: CMTimeMultiply(tenth, multiplier: 60))
        defer { try? FileManager.default.removeItem(at: url) }
        let whole = try Data(contentsOf: url)
        let framesStart = try #require(whole.range(of: Data("mdat".utf8))).upperBound
        try whole.prefix(framesStart + (whole.count - framesStart) / 2).write(to: url)

        let size = PixelSize(width: 64, height: 48)
        let reader = try await AVFoundationFrameRenderer(url: url).makeSequentialReader()
        _ = try await reader.frame(at: .zero, size: size)
        let error = try #require(await #expect(throws: SourceError.self) {
            for index in 0..<60 {
                _ = try await reader.frame(at: Time(seconds: Double(index) / 10), size: size)
            }
        })
        guard case .readingStopped(let seconds, _) = error else {
            Issue.record("the reader failed with \(error)")
            return
        }
        #expect(seconds > 0)
        #expect(seconds < 5.9)
    }

    @Test("a video whose frame times are rounded gives each of its frames once")
    func roundedTimes() async throws {
        // 29.97 frames a second in 600ths of a second. From the 25th frame on, times are rounded up, past the time that the rate gives.
        let frames = try (0..<50).map { index in
            let gray = UInt8(index * 5)
            return (pixels: try pixelBuffer(width: 64, height: 48) { _, _ in [gray, gray, gray] },
                    start: CMTime(value: CMTimeValue((Double(index) * 20.02).rounded()), timescale: 600))
        }
        let url = try await VideoFixture().write(frames, end: CMTime(value: 1001, timescale: 600))
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try await AVFoundationFrameRenderer(url: url)
        let (size, reader) = (PixelSize(width: 64, height: 48), renderer.makeSequentialReader())
        for index in 25..<50 {
            let time = Double(index) * 1001 / 30000
            let whole = try await renderer.frame(at: Time(seconds: time + 0.015), size: size)
            #expect(try await renderer.frame(at: Time(seconds: time), size: size) == whole, "renderer, frame \(index)")
            #expect(pixel(try await reader.frame(at: Time(seconds: time), size: size), x: 0.5, y: 0.5)[0].distance(to: pixel(whole, x: 0.5, y: 0.5)[0]).magnitude <= 2, "reader, frame \(index)")
        }
    }

    @Test("a video recorded on its side has the size and the frames of the picture as a player shows it")
    func rotated() async throws {
        // The left half is red and the right half blue before the quarter turn.
        let frame = try pixelBuffer(width: 64, height: 48) { column, _ in column < 32 ? [255, 0, 0] : [0, 0, 255] }
        let url = try await VideoFixture(transform: CGAffineTransform(rotationAngle: .pi / 2)).write([(frame, .zero)], end: tenth)
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try await AVFoundationFrameRenderer(url: url)
        let size = PixelSize(width: 48, height: 64)
        #expect(renderer.info.pixelSize == size)

        let rendered = try await renderer.frame(at: .zero, size: size)
        let read = try await renderer.makeSequentialReader().frame(at: .zero, size: size)
        for (name, buffer) in [("renderer", rendered), ("reader", read)] {
            let top = pixel(buffer, x: 0.5, y: 0.2)
            let bottom = pixel(buffer, x: 0.5, y: 0.8)
            // A quarter turn clockwise puts the left of the recording at the top.
            #expect(top[0] > 150 && top[2] < 100, "\(name): the top is \(top)")
            #expect(bottom[2] > 150 && bottom[0] < 100, "\(name): the bottom is \(bottom)")
            #expect(pixel(buffer, x: 0.2, y: 0.2)[0] > 150 && pixel(buffer, x: 0.8, y: 0.2)[0] > 150, "\(name): the top is one color across")
        }
    }

    @Test(
        "an HDR video comes out as a picture a GIF can hold: mid gray stays mid gray, from the renderer and a sequential reader alike",
        .enabled("this machine has no HEVC hardware or cannot write a 10-bit HEVC video, as a virtual machine has not and cannot") {
            guard VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC), let url = try? await writeHDRVideo() else { return false }
            try? FileManager.default.removeItem(at: url)
            return true
        }
    )
    func highDynamicRange() async throws {
        let url = try await writeHDRVideo()
        defer { try? FileManager.default.removeItem(at: url) }
        let renderer = try await AVFoundationFrameRenderer(url: url)
        let size = PixelSize(width: 64, height: 48)
        let rendered = pixel(try await renderer.frame(at: .zero, size: size), x: 0.5, y: 0.5)
        let read = pixel(try await renderer.makeSequentialReader().frame(at: .zero, size: size), x: 0.5, y: 0.5)
        for (name, gray) in [("renderer", rendered), ("reader", read)] {
            #expect(gray.allSatisfy { (60...200).contains($0) }, "\(name): mid gray came out as \(gray)")
            #expect(gray.max()! - gray.min()! <= 6, "\(name): gray came out colored, as \(gray)")
        }
        #expect(zip(rendered, read).allSatisfy { abs($0 - $1) <= 6 }, "the renderer gave \(rendered) and the reader \(read)")
    }
}
