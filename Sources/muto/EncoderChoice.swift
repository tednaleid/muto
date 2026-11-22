// ABOUTME: The GIF encoders the CLI can use, by the name given to --encoder.
// ABOUTME: The only place in the CLI that knows which encoder types exist.

import ArgumentParser
import MutoAdapters
import MutoCore
import MutoGIF

enum EncoderChoice: String, ExpressibleByArgument, CaseIterable {
    case imageio
    case muto

    var encoder: any Encoder {
        switch self {
        case .imageio: WholeFileEncoder(ImageIOGIFEncoder())
        case .muto: WholeFileEncoder(MutoGIFEncoder())
        }
    }
}
