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

/// Copies the picture of `video`, and the sound of `audio` when there is one, into an MP4 at `output`.
public func joinMedia(video: URL, audio: URL?, into output: URL) async throws {
    let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
    var copies: [TrackCopy] = []
    for (url, type) in [(video, AVMediaType.video), (audio, AVMediaType.audio)] {
        guard let url else { continue }
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: type).first else {
            if type == .video { throw MediaJoinError(description: "\(url.lastPathComponent) has no picture") }
            continue
        }
        let format = try await track.load(.formatDescriptions).first
        let reader = try AVAssetReader(asset: asset)
        let samples = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        reader.add(samples)
        let input = AVAssetWriterInput(mediaType: type, outputSettings: nil, sourceFormatHint: format)
        writer.add(input)
        guard reader.startReading() else {
            throw MediaJoinError(description: "\(url.lastPathComponent) could not be read: \(reader.error?.localizedDescription ?? "no reason given")")
        }
        copies.append(TrackCopy(reader: reader, output: samples, input: input))
    }
    guard writer.startWriting() else {
        throw MediaJoinError(description: "\(output.lastPathComponent) could not be written: \(writer.error?.localizedDescription ?? "no reason given")")
    }
    writer.startSession(atSourceTime: .zero)
    // The writer takes the tracks' samples in step with each other, so both are fed at once.
    await withTaskGroup(of: Void.self) { group in
        for copy in copies { group.addTask { await feed(copy) } }
    }
    await writer.finishWriting()
    guard writer.status == .completed else {
        throw MediaJoinError(description: "\(output.lastPathComponent) could not be written: \(writer.error?.localizedDescription ?? "no reason given")")
    }
}

/// Hands a track's samples to the writer as it asks for them, until the track has no more or the writer refuses one.
private func feed(_ copy: TrackCopy) async {
    let queue = DispatchQueue(label: "muto.media-joiner")
    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
        copy.input.requestMediaDataWhenReady(on: queue) {
            while copy.input.isReadyForMoreMediaData {
                guard let buffer = copy.output.copyNextSampleBuffer() else {
                    copy.input.markAsFinished()
                    done.resume()
                    return
                }
                // The reader ends a fetched file's track with a buffer that holds no samples, at the length the file wrongly claims.
                // Written, it would stretch the track to that length.
                guard CMSampleBufferGetNumSamples(buffer) > 0 else { continue }
                guard copy.input.append(buffer) else {
                    copy.input.markAsFinished()
                    done.resume()
                    return
                }
            }
        }
    }
}
