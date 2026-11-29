// ABOUTME: Writes a small video from pixel buffers for the adapter contract tests.
// ABOUTME: The settings a test changes are the codec, the rotation, where the header sits, and the colour properties.

import AVFoundation
import Foundation

struct VideoFixture {
    var codec: AVVideoCodecType = .h264
    var width = 64
    var height = 48
    /// The track's own timescale, so that frame times are not rounded to the file's default one.
    var timescale: CMTimeScale = 600
    /// How a player turns the frames, as a camera held on its side records.
    var transform: CGAffineTransform = .identity
    /// Whether the header comes before the frames in the file. A file cut short then still opens.
    var headerFirst = false
    /// Settings added to the codec, width and height.
    var moreSettings: [String: any Sendable] = [:]

    /// Writes the frames, each beginning at its own time, with the video ending at `end`.
    func write(_ frames: [(pixels: CVPixelBuffer, start: CMTime)], end: CMTime) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        writer.shouldOptimizeForNetworkUse = headerFirst
        var settings: [String: any Sendable] = [AVVideoCodecKey: codec, AVVideoWidthKey: width, AVVideoHeightKey: height]
        settings.merge(moreSettings) { _, added in added }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.mediaTimeScale = timescale
        input.transform = transform
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)
        for frame in frames {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(5))
            }
            adaptor.append(frame.pixels, withPresentationTime: frame.start)
        }
        input.markAsFinished()
        writer.endSession(atSourceTime: end)
        await writer.finishWriting()
        if let error = writer.error { throw error }
        return url
    }
}
