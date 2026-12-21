// ABOUTME: Writes a video file's picture and a sound file's sound into one MP4, without encoding either again.
// ABOUTME: A fetched video comes as two files in a layout AVFoundation reads the wrong length from; the file written here reads right.

@preconcurrency import AVFoundation
import Foundation

public struct MediaJoinError: Error, CustomStringConvertible {
    public let description: String
}

/// One track being copied: where its samples are read from and where they are written.
private struct TrackCopy: @unchecked Sendable {
    let reader: AVAssetReader
    let output: AVAssetReaderTrackOutput
    let input: AVAssetWriterInput
}

/// Copies the picture of `video`, and the sound of `audio` when there is one, into an MP4 at `output`. A cancelled task stops the copying.
public func joinMedia(video: URL, audio: URL?, into output: URL) async throws {
    let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
    var copies: [TrackCopy] = []
    for (url, type) in [(video, AVMediaType.video), (audio, AVMediaType.audio)] {
        guard let url, let copy = try await startCopy(of: type, from: url) else { continue }
        writer.add(copy.input)
        copies.append(copy)
    }
    guard writer.startWriting() else {
        throw MediaJoinError(description: "\(output.lastPathComponent) could not be written: \(writer.error?.localizedDescription ?? "no reason given")")
    }
    writer.startSession(atSourceTime: .zero)
    // The writer takes the tracks' samples in step with each other, so both are fed at once.
    let isWhole = await withTaskCancellationHandler { [copies] in
        await withTaskGroup(of: Bool.self) { group in
            for copy in copies { group.addTask { await feed(copy) } }
            return await group.allSatisfy { $0 }
        }
    } onCancel: { [copies] in
        for copy in copies { copy.reader.cancelReading() }
    }
    if Task.isCancelled || !isWhole { writer.cancelWriting() }
    try Task.checkCancellation()
    guard isWhole else { throw MediaJoinError(description: "The video that was fetched is damaged. Try again.") }
    await writer.finishWriting()
    guard writer.status == .completed else {
        throw MediaJoinError(description: "\(output.lastPathComponent) could not be written: \(writer.error?.localizedDescription ?? "no reason given")")
    }
}

/// Starts to read the first track of `type` in the file at `url`. Nil for a file without sound, when sound is asked for.
private func startCopy(of type: AVMediaType, from url: URL) async throws -> TrackCopy? {
    let asset = AVURLAsset(url: url)
    guard let track = try await asset.loadTracks(withMediaType: type).first else {
        if type == .video { throw MediaJoinError(description: "\(url.lastPathComponent) has no picture") }
        return nil
    }
    let (formats, timescale) = try await track.load(.formatDescriptions, .naturalTimeScale)
    let reader = try AVAssetReader(asset: asset)
    let samples = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
    reader.add(samples)
    guard reader.startReading() else {
        throw MediaJoinError(description: "\(url.lastPathComponent) could not be read: \(reader.error?.localizedDescription ?? "no reason given")")
    }
    let input = AVAssetWriterInput(mediaType: type, outputSettings: nil, sourceFormatHint: formats.first)
    // Left to itself the writer rounds the frames' times to a 600th of a second. At 29.97 frames a second that makes their lengths uneven,
    // and an output sampled from them shows some frames twice and leaves others out.
    if type == .video { input.mediaTimeScale = timescale }
    return TrackCopy(reader: reader, output: samples, input: input)
}

/// Hands a track's samples to the writer as it asks for them, until the track has no more or the writer refuses one.
/// Returns whether the track could be read to its end. The reader of a damaged file fails, or gives no samples and calls that the end.
private func feed(_ copy: TrackCopy) async -> Bool {
    let queue = DispatchQueue(label: "muto.media-joiner")
    return await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
        var hasSamples = false
        copy.input.requestMediaDataWhenReady(on: queue) {
            while copy.input.isReadyForMoreMediaData {
                guard let buffer = copy.output.copyNextSampleBuffer() else {
                    copy.input.markAsFinished()
                    done.resume(returning: hasSamples && copy.reader.status != .failed)
                    return
                }
                // The reader ends a fetched file's track with a buffer that holds no samples, at the length the file wrongly claims.
                // Written, it would stretch the track to that length.
                guard CMSampleBufferGetNumSamples(buffer) > 0 else { continue }
                hasSamples = true
                // The writer keeps the reason it refuses a sample.
                guard copy.input.append(buffer) else {
                    copy.input.markAsFinished()
                    done.resume(returning: true)
                    return
                }
            }
        }
    }
}
