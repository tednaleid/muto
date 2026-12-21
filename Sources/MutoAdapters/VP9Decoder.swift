// ABOUTME: Asks the system for its VP9 decoder, which a program has to do before AVFoundation opens a VP9 video for it.
// ABOUTME: Says whether this Mac has one.

import CoreMedia
import VideoToolbox

/// Whether this Mac decodes VP9 in hardware. Reading it the first time asks for the decoder.
let readsVP9: Bool = {
    VTRegisterSupplementalVideoDecoderIfAvailable(kCMVideoCodecType_VP9)
    return VTIsHardwareDecodeSupported(kCMVideoCodecType_VP9)
}()
