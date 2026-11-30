# Core's own pixel buffer is the only frame type at the encoder port

Frames cross the `Encoder` port as a Core `PixelBuffer` (a pixel size plus 8-bit sRGB RGBA bytes) with a `Time` delay, and never as a CoreGraphics, Core Image or library type. When this was decided the encoder and its license were open: gifski is AGPL, the app may become closed source and sandboxed, and an encoder written here was a live option. ADR 0003 records the choice that followed. A plain byte buffer lets any of those sit behind the port, including a separate program, and lets an encoder written here be a Foundation-only target with pure unit tests.

## Considered options

- **Pass `CGImage` or `CVPixelBuffer`.** Avoids one copy per frame. Rejected: it ties every encoder to Apple frameworks and puts framework types in a Core protocol.
- **Link `libgifski` now.** Rejected: it adds a Rust toolchain to the build and CI, and makes the distributed app AGPL before the owner has chosen that.

## Consequences

- Each frame is copied once into bytes, at the output size.
- The encoded file is written to a location the session is given, not returned as bytes, so its size is not limited by memory.
