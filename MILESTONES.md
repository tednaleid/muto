# Milestones

Build the core and CLI first, then the GUI on top. Do one milestone at a time. A milestone is done when its acceptance criteria pass and the full test suite is green. Stop and check in with the owner at the end of each milestone, and wherever a milestone says "owner decision".

Feature IDs (F1 …) refer to `REQUIREMENTS.md`. Rule numbers refer to "Semantics" in `PROJECT_FORMAT.md`.

## M0 · Skeleton

- Swift package with the four targets and the dependency rules from `CLAUDE.md`; an Xcode project or equivalent for the app target.
- Core value types (`Time`, `TimeRange`, `PixelSize`, `PixelRect`, `UnitRect`) and empty port protocols.
- Choose a TOML library (owner decision: propose one or two with licences).
- `docs/DEPENDENCIES.md` created; build/test/run commands written into `CLAUDE.md`.

**Done when:** `swift build` and `swift test` succeed, the CLI prints help, the app opens an empty window, and a test proves Core does not link Apple media frameworks (for example, Core builds for a target without them, or an import-linting check).

## M1 · Project model and planner (pure Core)

- `Project` model, defaults, validation with key paths.
- TOML decode/encode with round-trip tests.
- `SourceInfo` (duration, pixel size, nominal frame rate, per-frame presentation times and durations).
- `plan(project, sourceInfo) -> RenderPlan` implementing time rules 1 to 11 and space rules 12 to 21.
- Size-estimate extrapolation maths.

**Done when:** every semantic rule and every listed edge case has a passing unit test, with no file or framework access in any Core test.

## M2 · Decode, baseline encode, CLI

- Adapters: AVFoundation `FrameSource` for MP4/MOV; ImageIO `FrameSource` for GIF (per-frame delays preserved); Core Image `FrameCompositor`; ImageIO GIF `Encoder` as the always-available baseline.
- CLI commands `info`, `init`, `plan`, `render` with flag/project precedence and overwrite protection.
- Streaming pipeline: frames are pulled, composed and encoded without holding the clip in memory.

**Done when:** end-to-end tests render small video and GIF fixtures through the CLI and assert frame count, per-frame delays, dimensions and loop extension for: defaults, trim, a cut, speed, fps change, crop, each loop mode, and one zoom region. Zoom works from a project file here even though there is no GUI for it yet.

## M3 · Encoder bake-off (owner decision)

- Add encoder adapters behind the port for gifski, msf_gif and zengif (MIT quantiser), each optional at build time.
- A script or CLI subcommand that renders the owner's sample recordings with every encoder at comparable settings and writes a report: encode time, file size, and the output files for side-by-side viewing.

**Done when:** the report exists for at least three real recordings supplied by the owner. The owner then chooses the default encoder and the licence position; record the decision in `docs/DEPENDENCIES.md`.

## M4 · GUI shell: open, play, trim, export

- Document-based app; "Open With" registration at Alternate rank (verify defaults are unchanged), Dock and window drag-and-drop (F1).
- Window layout from `REQUIREMENTS.md` section 4: preview, toolbar, timeline with ruler, filmstrip thumbnails and playhead.
- Draft playback driven by the render plan (F2); trim in/out by dragging the clip ends and with I/O (F3).
- Settings panel as a plain toggle with Format, Size, Frame rate, Speed, Loop, Quality (F5, F6, F7, F10, F11).
- Export… through a save panel with the default name and no silent overwrite; Copy (F15, without drag-out yet).
- Undo/redo for every edit.

**Done when:** the owner can open an MP4 and a GIF from Finder, trim, change each setting and see it reflected in draft playback, and export a correct GIF. The CLI given the equivalent project produces an identical plan (assert with `plan --json`).

## M5 · Exact preview and size estimate

- Sampled size estimate with debounce (F13).
- Background full encode, cancellation on edit, exact preview playback, exact size, status pill (F14).
- Export, Copy and drag-out reuse the encoded bytes; Export shows progress when pressed early (F15).
- Measure encode times on real recordings and set the threshold for on-demand exact preview.

**Done when:** changing a setting shows an estimate promptly and converges to exact; Export after convergence is instant; estimates on the owner's samples are within a tolerance agreed with the owner.

## M6 · Blade tool and segments

- Blade tool, split at playhead, segment selection, delete, edge trimming, segment rendering in the filmstrip (F4).

**Done when:** cuts made in the GUI round-trip through a saved project file and render identically from the CLI.

## M7 · Crop, project files, presets

- Crop tool with on-preview rectangle (F8).
- Save/Open project (⌘S) as a sidecar TOML (F17).
- Built-in presets including "GitHub (fit under 10 MB)", which searches settings to meet the limit (F16).

## M8 · Zoom track UI

- Zoom track in the timeline, region bars, viewport rectangle on the preview locked to the output aspect ratio, whole-frame/zoomed toggle, upscaling warning (F9).

**Done when:** regions created in the GUI match the same regions written by hand in a project file, frame for frame.

## M9 · Animated WebP export

- libwebp encoder adapter; format selector enables it; the planner's GIF-specific timing rules (centisecond delays, 2 cs minimum, 50 fps cap) apply only to GIF.

## M10 · Text overlays

- Activate `[[text]]` in the format and planner; text tool, on-preview editing, time range on a track (F12).

## M11 · MP4 export

- AVAssetWriter adapter for H.264; MP4 → MP4 and GIF → MP4; even dimensions; ping-pong written as frames. Audio handling per owner decision.

## Later ideas (not scheduled)

- Finder Quick Action; user-saved presets; batch conversion from the CLI; per-frame delay editing; segment reordering; APNG/AVIF; our own GIF encoder tuned for screen recordings.
