# CLAUDE.md

**Muto** is a native macOS tool for turning screen recordings (MP4/MOV) and existing GIFs into well-made GIFs: trim, cut, crop, zoom, change speed and frame rate, then export. It ships as a Swift library, a CLI (`muto`), and a GUI app that share one core. The name is from Latin *muto*, "I change", by way of the mutoscope.

Read these before starting work:

- `docs/REQUIREMENTS.md`: what the product does, GUI and CLI behaviour.
- `docs/PROJECT_FORMAT.md`: the TOML project file and the exact semantics of every field.
- `docs/MILESTONES.md`: build order and acceptance criteria. Work on one milestone at a time, in order.

## Architecture (hexagonal: ports and adapters)

One Swift package, four targets. Dependencies point inward only.

| Target | Contains | May import |
|---|---|---|
| `MutoCore` | Project model, validation, the planner, timing and geometry maths, size-estimate maths, project file encode/decode, port protocols | Foundation only (plus the TOML dependency) |
| `MutoAdapters` | Implementations of the ports: AVFoundation video source, ImageIO GIF source, Core Image compositor, encoders, file-system project store | Core, Apple frameworks, encoder libraries |
| `muto` (CLI) | Argument parsing, progress output, exit codes | Core, Adapters, swift-argument-parser |
| `MutoApp` | SwiftUI app with an AppKit timeline view | Core, Adapters |

Rules:

1. **Core never imports AVFoundation, CoreGraphics, CoreImage, AppKit or SwiftUI.** It defines its own small value types (`Time`, `TimeRange`, `PixelSize`, `PixelRect`, `UnitRect`). Adapters convert at the boundary.
2. **Ports are protocols declared in Core.** At minimum: `FrameSource` (source facts and frames by time), `FrameCompositor` (apply viewport, scale, overlays to a frame), `Encoder` (consume composed frames with delays, produce bytes), `ProjectStore` (load/save project files).
3. **The planner is the heart of the system.** `plan(project, sourceInfo) -> RenderPlan` is a pure function. A `RenderPlan` is an ordered list of output frames; each says which source time to sample, which source rectangle to show, the display delay, and any overlays. Preview, size estimation, CLI export and GUI export all consume the same plan. Never duplicate planning logic in the app or an adapter.
4. **All rounding lives in the planner** (frame-rate sampling, GIF delay quantisation, viewport pixel snapping). Adapters do what the plan says.
5. The GUI holds a `Project` value as its document state. Every user edit produces a new `Project` (value semantics), which gives undo/redo through `UndoManager` for free.
6. Encoders are interchangeable behind the `Encoder` port. Nothing outside the adapter for a given encoder may know which library it uses.

## Testing

- Use Swift Testing (`import Testing`).
- **Core is tested with plain unit tests on pure functions.** No fixtures on disk, no async, no frameworks. Every rule in `docs/PROJECT_FORMAT.md` under "Semantics" needs at least one test, and the edge cases listed there need their own.
- Write the test first for planner behaviour. The planner is where bugs will be subtle.
- Adapters get integration tests against tiny fixtures checked into `Tests/Fixtures/` (a few frames, small dimensions; generate them in code where possible).
- The CLI gets end-to-end tests: render a fixture with a project file, then assert on the output (frame count, per-frame delays, dimensions, loop extension). `muto plan --json` exists so plans can be asserted without encoding.
- No test may require the GUI. GUI logic that deserves a test belongs in Core or in a view model that can be tested without a window.
- Run the full test suite before declaring a milestone done.

## Dependencies and licensing

- Ask the owner before adding any third-party dependency. Record each one in `docs/DEPENDENCIES.md` with its licence and why it is needed.
- **gifski is AGPL-3.0** (commercial licence available from its author). It is allowed as one encoder adapter. The owner has not yet decided whether the app will be open source, so keep gifski strictly behind the `Encoder` port and make the build work without it (a build flag or separate target).
- **Do not copy, paste, port or closely translate source code from AGPL or GPL projects** (gifski, libimagequant, gifsicle and others) into this repository. Reading their documentation, public API descriptions and the published papers and articles about their techniques is fine. If we later write our own encoder, it must be written from the GIF89a specification and published algorithms, not from those projects' source.
- Code from MIT/BSD/Apache projects may be used with attribution, but still ask first.

## Conventions

- Swift 6 language mode, strict concurrency. Minimum macOS 26.
- Times in the project file are seconds on the **source** timeline (see the format doc). Do not store output-timeline times anywhere persistent.
- The app is not sandboxed and is signed with Developer ID. Do not add sandbox entitlements.
- The CLI and app never overwrite an existing file without an explicit instruction (`--overwrite`, or the user confirming in a save panel).
- Do not change the project file format without updating `docs/PROJECT_FORMAT.md` and its tests in the same change, and tell the owner.
- Keep these docs current. If an implementation decision contradicts a doc, stop and raise it instead of silently diverging.

## Commands

Fill these in during Milestone 0 and keep them accurate:

- Build: `swift build`
- Test: `swift test`
- Run CLI: `swift run muto --help`
- Build app: (to be defined in M0)
