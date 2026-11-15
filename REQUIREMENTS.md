# Requirements

Product name: **Muto**. CLI command: `muto`.

## 1. Purpose

The owner records demos with CleanShot X, which captures GIF and MP4 well but cannot edit a GIF or convert an MP4 to a GIF afterwards. GIF Brewery 3 used to fill that gap; it is Intel-only, unmaintained, and stops running when Rosetta is removed. This project replaces that workflow: **open an existing GIF or MP4, edit it, export a GIF**, with the polish of a good native Mac utility.

It is a personal tool first. It may be open-sourced later; that is undecided.

### Non-goals

- Screen recording or capture of any kind.
- Cloud storage, syncing, sharing links, accounts.
- Overlays other than text (no images, shapes, stickers).
- Audio. GIF has none; MP4 export (later phase) drops or passes through audio as decided then.
- Being the default app for any file type.

## 2. Inputs and outputs

| | First versions | Later phases |
|---|---|---|
| Input | MP4, MOV (H.264, HEVC, ProRes), GIF | Animated WebP |
| Output | GIF | Animated WebP, MP4 (H.264) |

Defaults with no edits: same pixel size as the source, same playback speed, loop forever, frame rate equal to the source rate snapped to the nearest rate GIF can represent exactly (see the format doc). Exporting immediately after opening must produce a sensible file.

## 3. Features

IDs are for reference in milestones and commit messages.

### Editing

- **F1 Open** a GIF or video by Finder "Open With", drag onto the Dock icon, drag onto the window, File > Open, or a CLI argument.
- **F2 Play and scrub.** Play/pause, frame step, scrub by dragging the playhead. Playback shows the edit as it will export (see section 5).
- **F3 Trim** the start and end.
- **F4 Cuts.** A blade tool splits the clip at the playhead into segments. A segment can be selected and deleted; segment edges can be dragged to trim either side of a cut. Model: a list of kept source ranges.
- **F5 Speed.** A single multiplier for the whole clip, 0.25x to 4x, default 1x.
- **F6 Frame rate** of the output, chosen from rates GIF can represent exactly, or "source" to keep a GIF source's own frames and delays.
- **F7 Loop mode:** once, forever, ping-pong (forward then backward, forever).
- **F8 Crop** to a rectangle of the source.
- **F9 Zoom regions.** Over a time range, show a smaller viewport of the (cropped) frame, easing in and out. The output size and aspect ratio never change. Several regions may exist; adjacent regions with different viewports produce a pan.
- **F10 Output size** by width, height or percentage, preserving aspect ratio.
- **F11 Quality** 1 to 100. Advanced encoder options (lossy level, dithering, colour count) are exposed only where the active encoder supports them.
- **F12 Text overlays** (later phase): text with a time range, position, size and colour.

### Feedback

- **F13 Size estimate** shown at all times, updating as settings change, replaced by the exact size once a full encode of the current settings has finished.
- **F14 Exact preview.** The main viewer shows the real encoded output once it is ready (section 5).

### Export

- **F15 Export** through a save panel, **Copy** to the clipboard, and **drag out** of a thumbnail. Nothing is written to disk until the user confirms a destination.
- **F16 Presets** for export settings: Match source, GitHub (fit under 10 MB), Slack, Tiny, plus user-saved presets (later phase).
- **F17 Project file.** The complete edit can be saved to and loaded from a TOML file (see `PROJECT_FORMAT.md`).

## 4. GUI

A design canvas with mockups exists at https://claude.ai/artifact/AiiL8pNhREao42ysqwTfrF (direction "A · Compact" and its state artboards are the chosen design; B and C were not chosen). The description below is authoritative if the link is unavailable.

### Window layout

One window per document, dark appearance, top to bottom:

1. **Title bar:** file name centred; source facts on the right (pixel size, frame rate, duration).
2. **Preview:** fills all remaining space. A small status pill in its top-left corner reads "Exact preview" or "Draft preview · encoding…".
3. **Toolbar** (one slim row):
   - Left: tools. Select (A), Blade (B), Crop (C), Text (T, later phase). The active tool is highlighted.
   - Centre: play/pause and a monospaced timecode "current / total".
   - Right: size readout ("2.31 MB exact" or "≈ 2.0 MB estimate"), settings toggle (sliders icon), Export… button (accent colour).
4. **Timeline:** a time ruler; a zoom track (present once zoom regions exist or the user adds one); a filmstrip track of thumbnails drawn as rounded segments separated by small gaps at each cut; a playhead spanning the tracks. A one-line hint under the tracks describes the selection ("Segment 2 of 3 selected · 1.9 s · ⌫ to delete").

### Settings panel

- A floating panel over the right side of the preview. It does not resize the preview.
- **It is a plain toggle:** the sliders icon or ⌘I shows it, the same again hides it. Pointer position never shows or hides it. The app remembers whether it was open.
- Contents, top to bottom: Preset, Format, Size, Frame rate, Speed (with resulting duration), Loop, Quality, then a footer with a drag-out thumbnail and the size.
- When ping-pong is chosen, show a one-line note that file size and duration roughly double.

### Timeline behaviour

- Blade tool: clicking the filmstrip (or pressing B then clicking, or a "split at playhead" shortcut) splits the segment under the playhead.
- Select tool: click a segment to select it; ⌫ deletes it and the remaining segments close up; dragging a segment edge trims that side.
- The timeline shows **source time**. Deleted ranges disappear from the filmstrip (segments close up) but the ruler labels remain source times.
- Zoom track: a region is a bar on the zoom track labelled with its zoom percentage. Drag the bar to move it in time, drag its ends to change its range. With a region selected, a viewport rectangle locked to the output aspect ratio appears over the preview; drag it to move, drag a corner to resize. A toggle switches the preview between "show the zoomed result" and "show the whole frame with the rectangle".
- Crop tool: a crop rectangle with handles over the preview; Return applies, Escape cancels.

### Keyboard

Space play/pause · ←/→ step one frame · J/K/L shuttle · I/O set trim in/out · A select · B blade · C crop · ⌫ delete selected segment or region · ⌘I settings panel · ⌘E export · ⌘C copy output · ⌘S save project · ⌘Z/⇧⌘Z undo/redo.

### Finder integration

- Declare document types for `com.compuserve.gif`, `public.mpeg-4` and `com.apple.quicktime-movie` with role Editor and **`LSHandlerRank` = `Alternate`**, so the app appears under "Open With" but never becomes the default. Verify after install that defaults did not change.
- Later phase: a Finder Quick Action "Convert to GIF with defaults".

## 5. Preview and export model

The viewer converges on the real output, so there is no separate export preview.

1. **Draft (instant).** Any edit is reflected immediately by playing source frames according to the current render plan: kept ranges, speed, output frame cadence, loop mode, crop and zoom viewport are all visible live. The pill reads "Draft preview".
2. **Background encode.** After settings have been stable for a short debounce, the app encodes the full output in the background with the current settings. Any edit cancels and restarts it.
3. **Exact.** When the encode finishes, the viewer switches to playing the decoded frames of the encoded output, the pill reads "Exact preview", and the size readout shows the true size. The encoded bytes are kept in memory.
4. **Export…** If an exact result exists, open the save panel at once and write those bytes. If not, the Export button becomes a progress indicator until the encode finishes, then the save panel opens. Default location: the source's folder. Default name: `<source name>-edited.<ext>`, with a number appended if that exists. Never overwrite without the save panel's own confirmation.
5. **Copy** and **drag-out** use the same bytes and wait in the same way.

For long or very large clips where a full background encode is too slow or memory-hungry, fall back to exact-preview on demand (a button) and keep the estimate; decide the threshold from measurements in the relevant milestone.

## 6. Size estimate

GIF size is content-dependent and non-linear, so estimate by sampling:

- On each settings change (debounced), encode a few short **contiguous** runs of planned frames spread across the clip at the real settings, measure bytes per frame, extrapolate to the full frame count, and add fixed overhead.
- Present it as approximate ("≈ 2.0 MB"). Replace it with the exact size when the background encode completes.
- The extrapolation maths is a pure function in Core with unit tests; the sampling encode runs through the `Encoder` port.
- When a preset has a size limit (GitHub: 10 MB), show whether the estimate fits, using text and an icon, not colour alone.

## 7. CLI

Binary name `muto`. The CLI is a thin shell over Core and Adapters; it must not contain logic the GUI would need to duplicate.

```
muto render <input> [-o <output>] [--project <file.toml>] [options]
muto plan   <input> [--project <file.toml>] [options] [--json]
muto info   <input> [--json]
muto init   <input>            # print a project file with defaults for this input
```

- `render` options mirror the project file: `--keep <start:end>` (repeatable), `--trim <start:end>`, `--speed`, `--fps`, `--loop once|forever|ping-pong`, `--crop x,y,w,h`, `--width`, `--height`, `--scale`, `--quality`, `--format`, `--encoder`, `--overwrite`.
- Precedence: built-in defaults < project file < command-line flags.
- With `--project` and no `<input>`, use the `source` named in the project file, resolved relative to that file.
- Default output path: `<input name>-edited.<ext>` beside the input. Refuse to overwrite unless `--overwrite`.
- `plan` prints the render plan without decoding frames beyond what is needed for source facts. `--json` output is stable and is what end-to-end tests assert on.
- Progress goes to stderr; machine-readable output goes to stdout. Non-zero exit codes for invalid project (with field-level messages), unreadable input, and encode failure.

## 8. Encoders

- The encoder is chosen through the `Encoder` port. An early milestone is a **bake-off** on the owner's real recordings comparing encode time, file size and visual quality.
- Candidates: gifski (AGPL-3.0, provisional default), msf_gif (public domain/MIT), zengif with an MIT quantiser, Apple ImageIO (no dependency; also the baseline that must always work).
- The build must succeed and the product must work with only the ImageIO encoder present.
- Later: libwebp (BSD) for animated WebP; AVAssetWriter for MP4.
- Writing our own encoder is a possible later project; see the licensing rule in `CLAUDE.md`.

## 9. Technical notes and pitfalls

- **GIF timing.** Delays are whole centiseconds. Browsers treat very small delays as 100 ms, so never emit a delay under 2 cs; the maximum real rate is 50 fps. Exact rates are 100/n fps for integer n ≥ 2 (50, 33.3, 25, 20, 16.7, 14.3, 12.5, 10 …).
- **GIF sources have per-frame delays** that are often uneven. Preserve them; never assume a constant rate.
- **Looping** is stored in the NETSCAPE2.0 extension; omit it for "once". Ping-pong is not a GIF feature: the reversed frames are written into the file.
- **Memory.** Never hold full-resolution frames for the whole clip. Stream frames from the source during encode; cache only downscaled frames for thumbnails and draft playback.
- **Colour.** Convert to sRGB before quantising; tone-map HDR sources. Apply a video's preferred transform (rotation).
- **Zoom and pan are expensive in GIF** because every pixel changes on every frame during the move. The size estimate must sample inside zoom transitions so this cost is visible.
- **Zoom softness.** A viewport smaller than the output size is upscaled. Warn in the UI when a region would be upscaled beyond the source resolution.
- **Large outputs.** Warn above roughly 1600 px width or when the estimate is very large.
- H.264 output (later) needs even dimensions.

## 10. Open questions for the owner

- Bundle identifier. Before any public release, check the name "Muto" for conflicts (Homebrew, App Store, GitHub, trademark register).
- Encoder default and licence position, after the bake-off.
- Whether the GUI should offer to reload a sidecar project file automatically when its source is opened.
- Default frame rate for 60 fps sources: 50 (largest files) or 25.
- Whether MP4 export keeps the source audio.
