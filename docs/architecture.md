# Architecture

Hexagonal: ports and adapters. Dependencies point inward only.

## Targets

| Target | Built by | Contains | May import |
|---|---|---|---|
| `MutoCore` | SwiftPM | Project model, validation, planner, timing and geometry math, size-estimate math, `Editor`, port protocols | Foundation |
| `MutoAdapters` | SwiftPM | Implementations of the ports | Core, Apple frameworks, encoder libraries |
| `MutoGIF` | SwiftPM | A GIF `Encoder` written here from the GIF89a specification and published algorithms | Core, Foundation |
| `MutoDevHTTP` | SwiftPM | Debug-only HTTP server, router, `DevHTTPSurface` port | Core, Network |
| `muto` | SwiftPM | CLI: argument parsing, progress output, exit codes | Core, Adapters, GIF |
| `Muto` app | xcodegen | SwiftUI shell, AppKit timeline and preview, composition root | all of the above |

Two checks enforce the direction. The compiler rejects a Core import of another package target, because Core declares no dependencies. `just lint` runs an import check that rejects AVFoundation, CoreGraphics, CoreImage, CoreMedia, ImageIO, AppKit, SwiftUI and Network in `Sources/MutoCore`.

## Ports

All are protocols. All except `DevHTTPSurface` are declared in Core.

| Port | Responsibility | Adapters |
|---|---|---|
| `FrameRenderer` | Source facts (duration, pixel size, nominal frame rate), the source frame for a source time scaled to a size, a reader of frames in order, the drawing of captions on a frame, and the resampling of a part of a frame. Decoding, rotation, color conversion and scaling happen behind it. The crop, the viewport and the choice of captions are Core's, which wraps a renderer in others that use these. | AVFoundation video; ImageIO GIF. `openSource` in the adapters picks one by the file's contents |
| `Encoder` | Consume composed frames with delays, produce bytes | One per encoder |
| `SoundPlayer` | Play a source's sound for the preview from a source time, at a speed, with the pitch kept. When it plays is Core's `soundCue` | AVFoundation, the audio track alone; `openSound` gives none for a source without sound |
| `DevHTTPSurface` | Everything the dev server may read or do | The app |

### The encoder boundary

A session also reports the bytes it has written so far, which the size estimate uses to find the costly frames; an encoder that cannot tell reports 0 and the estimate spreads its runs evenly. Only Core types cross the `Encoder` port: a `PixelBuffer` (a `PixelSize` plus 8-bit sRGB RGBA bytes) and a `Time` delay that the planner has already quantized for the target format. A session writes to a file location it is given, so a large result is never held in memory. The app and the CLI wrap their encoder in `WholeFileEncoder`, which has it write beside the output and moves the result into place when the session finishes, so the output never holds part of a file. An encoder declares its formats and the advanced options it supports. Nothing outside an encoder's adapter knows which library or program it uses. See `docs/adr/0002-core-pixel-buffer-at-the-encoder-port.md`.

## The planner

`plan(_:source:timing:) -> RenderPlan` is a pure function. Each output frame in a `RenderPlan` names the source time to sample and the display delay. The plan carries the zoom regions and the captions, and a frame's viewport, in source pixels, and its captions are found from its source time (`PlannedZoom.viewport(at:)`, `RenderPlan.captions(at:)`), so the preview can ask for them at any time, not only at a planned frame's. The rules are numbered in `PROJECT_FORMAT.md`.

- All rounding lives in the planner: frame sampling, delay quantization, output size.
- Delay quantization depends on the output format. The planner takes a timing model (delay unit and minimum delay) for the format; the GIF rules apply only to GIF.
- The preview, the size estimate, the CLI and export all consume the same plan. Playback asks the planner for the same frames with delays that are not rounded to the format's units, and Core's `PlaybackSchedule` says which frame is on show at each refresh of the screen; the app holds the display link and reads one frame ahead. The preview displays frames pulled through the same `FrameRenderer` that export uses. Export and playback take their frames from the renderer's `SequentialFrameReader`, which reads them in order; for video it decodes the file as a stream, which is several times faster than seeking for each frame. A still preview frame is read by seeking. A crop is applied in Core, by `FrameRenderer.cropped(to:)`: it reads the whole frame at the size that brings the crop to the size asked for and cuts the crop out of it, so no adapter knows about crops. The part cut out is whole pixels, so at a reduced size its edges may be up to half an output pixel from the crop's. For an SDR video the two give the same pixels at any size that keeps the frame's shape exactly. For an HDR video they differ a little: the stream is tone-mapped when it is drawn and the seek by AVFoundation, by under one level in 255 on average at full size on the iPhone sample.
- There is one frame port, not a source port and a compositor port. Passing full-size frames between two ports as bytes would copy every frame twice; the video and GIF sources and the compositor are details inside the adapter.

## Long sources

A source may be hours long while the edit keeps seconds of it. Cost must follow the segments, not the source.

- Opening a video reads its duration, pixel size and nominal frame rate, and nothing per frame. The planner names a source time for each output frame; the video `FrameRenderer` picks the frame whose display interval contains that time (rule 6).
- Export and the background encode decode only inside segments, reading forward through each one.
- Thumbnails are produced only for the visible part of the timeline, at thumbnail size.
- Nothing proportional to the whole source is held in memory.

## The editor

`Editor` is the sole mutator of a `Project`. It is Foundation-only and lives in Core.

- What is undone and redone is the `Project` value. Each edit produces a new value; undo and redo are stacks of values.
- The playhead and the selection are held by the editor and are not part of undo. The tool in use is held by the app's model.
- Views and the dev server call the same editor methods. A view holds no edit logic.

## Testing

| Layer | Target | What it covers | Budget |
|---|---|---|---|
| Unit | `MutoCoreTests`, `MutoGIFTests`, `MutoDevHTTPTests` | Planner, validation, timing, geometry, editor, CLI flag mapping; the GIF encoder read back by a reader written for the tests; dev-server routing against a fake surface | Under 5 seconds |
| Contract | `MutoAdapterTests` | Each adapter against frames generated in code: decoded frame times, written delays, loop metadata, pixel size | Enforced in `just check` |
| Running app | none | Driven by hand or by an agent through `just inspect-*` | Not automated |

Rules:

- A contract test asserts only what a fake cannot tell us. If the assertion would hold against a fake, it belongs in the unit layer.
- Planner and editor behavior is never tested through an adapter, the CLI process or the GUI.
- Test doubles are hand-written recording fakes. No mocking framework.
- No test spawns the CLI. No test needs a window. No media files are checked in.

## Dev server

Present only in debug builds, and only when the app is launched with `--dev`.

- Every file in `MutoDevHTTP` is wrapped in `#if DEBUG`.
- It binds to loopback, port 9876.
- The app has a window for each source, and the server acts on the one in front: `/state` describes it and says how many windows are open, and input goes to it. `POST /open` opens its file in that window in place of what is there, so that one window can be driven through many files; a file opened the way a user opens one (`open -a` with the debug app and a file) goes to a window of its own.
- Routes call `DevHTTPSurface`, which the app implements over its model and `Editor`. Tests use a recording fake of the surface. The routes are `GET /state`, `/project`, `/plan` and `/screenshot`, and `POST /open`, `/action`, `/play`, `/pause`, `/tool`, `/export`, `/save-project`, `/key`, `/type`, `/click` and `/drag`. Only `/action` performs an `EditorAction`; the others read or act on the app's model.
- A request that carries an `Origin` header is refused, since that is what a page in a web browser sends and the tools this server is for do not.
- Each route has a `just inspect-*` recipe. Screenshots are written to `.llm/inspect/` and the recipe prints the path.
- Input routes (`key`, `type`, `click`, `drag`) are the exception to calling `Editor`: they post keyboard and pointer events to the window, so the views, focus and menu shortcuts are what is exercised. Points are measured from the top left of the window's content.
- Input is refused unless the app is in front of every other app. AppKit drops part of the input to a window behind another app (the first click on a view, and keys meant for a text field), so a result from there would mislead. `just inspect-front` brings it forward; `just run-bg` launches it behind.
- Input does not reach popup menus, and cannot show the cursor's shape.

## Sandbox readiness

The app is not sandboxed and is signed with Developer ID. It is written so the sandbox can be turned on later:

- Files are read and written only at locations the user chose: an open panel, a save panel, or a drop.
- A project file is saved through an explicit save, never written beside the source automatically.
- The CLI is a separate product of the package. The app carries a copy in `Contents/Helpers` for the user to link to, and does not run it.
- Linking the command into `~/.local/bin` writes outside the places the user chose, so a sandboxed build would leave that menu item out.
- An adapter that runs an external program works only in an unsandboxed build and must have a fallback.

## Licensing

- GIF is written by `MutoGIF`, which is ours. gifski (AGPL-3.0, with a commercial license available from its author) is not linked or bundled. The bake-off script runs gifski and gifsicle as separate programs when they are installed, to compare their output. See `docs/adr/0003-gif-encoder-written-here.md`.
- Do not copy, paste, port or closely translate source from AGPL or GPL projects (gifski, libimagequant, gifsicle and others). Reading their documentation, public API descriptions and published papers is fine.
- An encoder written here must be written from the format specification and published algorithms.
- Code from MIT, BSD or Apache projects may be used with attribution, after asking the owner.
- Muto is under the MIT license. The app bundle carries `LICENSE` and, in `Licenses`, the license of each dependency in it.
- Every dependency is recorded in `docs/DEPENDENCIES.md` with its license and its reason.
