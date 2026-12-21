// ABOUTME: Contract tests for joining a fetched video's picture and sound into one file of the right length.
// ABOUTME: The picture is written as YouTube lays it out: in fragments, after a header that already claims the whole length.

import AVFoundation
import Foundation
import MutoAdapters
import Testing

/// Collects a segmented file as its writer hands it over.
private final class Segments: NSObject, AVAssetWriterDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var parts = Data()
    var data: Data { lock.withLock { parts } }

    func assetWriter(_ writer: AVAssetWriter, didOutputSegmentData segmentData: Data, segmentType: AVAssetSegmentType) {
        lock.withLock { parts.append(segmentData) }
    }
}

/// Twenty frames of picture in fragments, each `frame` long: two seconds of it unless told otherwise.
private func writeFragments(frame length: CMTime = CMTime(value: 60, timescale: 600)) async throws -> Data {
    let writer = AVAssetWriter(contentType: .mpeg4Movie)
    writer.outputFileTypeProfile = .mpeg4AppleHLS
    writer.preferredOutputSegmentInterval = CMTime(seconds: 1, preferredTimescale: 600)
    writer.initialSegmentStartTime = .zero
    let segments = Segments()
    writer.delegate = segments
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 64, AVVideoHeightKey: 48])
    input.mediaTimeScale = length.timescale
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
    writer.add(input)
    try #require(writer.startWriting())
    writer.startSession(atSourceTime: .zero)
    for frame in 0..<20 {
        var made: CVPixelBuffer?
        CVPixelBufferCreate(nil, 64, 48, kCVPixelFormatType_32BGRA, nil, &made)
        while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
        adaptor.append(try #require(made), withPresentationTime: CMTimeMultiply(length, multiplier: Int32(frame)))
    }
    input.markAsFinished()
    writer.endSession(atSourceTime: CMTimeMultiply(length, multiplier: 20))
    await writer.finishWriting()
    return segments.data
}

/// Makes the header claim `seconds` of its own, on top of which a reader adds the fragments.
private func claim(seconds: Int, in file: Data) throws -> Data {
    var file = file
    // Where the timescale is, counted from the box's name, and whether the duration follows it, in a box of version 0.
    for box in ["mvhd", "mdhd"] {
        let name = try #require(file.range(of: Data(box.utf8)))
        try #require(file[name.upperBound] == 0)
        let timescale = name.lowerBound + 16
        let units = file[timescale..<timescale + 4].reduce(0) { $0 << 8 | Int($1) }
        let duration = withUnsafeBytes(of: UInt32(units * seconds).bigEndian) { Data($0) }
        file.replaceSubrange(timescale + 4..<timescale + 8, with: duration)
    }
    return file
}

private func frameTimes(of file: URL) async throws -> [CMTime] {
    let asset = AVURLAsset(url: file)
    let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
    let reader = try AVAssetReader(asset: asset)
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
    reader.add(output)
    try #require(reader.startReading())
    var times: [CMTime] = []
    while let sample = output.copyNextSampleBuffer() {
        if CMSampleBufferGetNumSamples(sample) > 0 { times.append(sample.presentationTimeStamp) }
    }
    return times.sorted()
}

private func writeSound(seconds: Int) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("muto-\(UUID().uuidString).m4a")
    let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
    let count = AVAudioFrameCount(44100 * seconds)
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count))
    buffer.frameLength = count
    try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44100, AVNumberOfChannelsKey: 1]).write(from: buffer)
    return url
}

@Suite("Joining picture and sound")
struct MediaJoinerTests {
    @Test("a picture that claims twice its length is joined with its sound at its true length", arguments: [true, false])
    func trueLength(withSound: Bool) async throws {
        let folder = FileManager.default.temporaryDirectory
        let picture = folder.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        let joined = folder.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        try claim(seconds: 2, in: try await writeFragments()).write(to: picture)
        let sound = withSound ? try writeSound(seconds: 2) : nil
        defer { for file in [picture, joined, sound].compactMap({ $0 }) { try? FileManager.default.removeItem(at: file) } }
        // Without this the test would pass on a file that never had the fault.
        #expect(abs(try await AVURLAsset(url: picture).load(.duration).seconds - 4) < 0.1)

        try await joinMedia(video: picture, audio: sound, into: joined)
        let asset = AVURLAsset(url: joined)
        #expect(abs(try await asset.load(.duration).seconds - 2) < 0.1)
        #expect(try await asset.loadTracks(withMediaType: .video).count == 1)
        #expect(try await asset.loadTracks(withMediaType: .audio).count == (withSound ? 1 : 0))
    }

    @Test("each frame keeps its exact time, at a rate that is no whole number")
    func exactTimes() async throws {
        let folder = FileManager.default.temporaryDirectory
        let picture = folder.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        let joined = folder.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        defer { for file in [picture, joined] { try? FileManager.default.removeItem(at: file) } }
        let length = CMTime(value: 1001, timescale: 30000)
        try await writeFragments(frame: length).write(to: picture)
        try await joinMedia(video: picture, audio: nil, into: joined)

        let times = try await frameTimes(of: joined)
        #expect(times.count == 20)
        #expect(zip(times.dropFirst(), times).allSatisfy { $0 - $1 == length })
    }

    @Test("a sound file that breaks off is an error, not a shorter video")
    func brokenSound() async throws {
        let folder = FileManager.default.temporaryDirectory
        let picture = folder.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        let joined = folder.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        try await writeFragments().write(to: picture)
        let sound = try writeSound(seconds: 20)
        defer { for file in [picture, joined, sound] { try? FileManager.default.removeItem(at: file) } }
        // The header comes first in the file, and still tells of the samples that are cut off.
        let whole = try Data(contentsOf: sound)
        try whole.prefix(whole.count / 2).write(to: sound)
        await #expect(throws: (any Error).self) { try await joinMedia(video: picture, audio: sound, into: joined) }
    }

    @Test("a join whose task is cancelled ends as cancelled")
    func cancelled() async throws {
        let folder = FileManager.default.temporaryDirectory
        let picture = folder.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        let joined = folder.appendingPathComponent("muto-\(UUID().uuidString).mp4")
        try await writeFragments().write(to: picture)
        defer { for file in [picture, joined] { try? FileManager.default.removeItem(at: file) } }
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await joinMedia(video: picture, audio: nil, into: joined)
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
