# Project file format (version 1)

A project file is a TOML document that fully describes an edit of one source file. Given the same source and project file, `muto render` and the GUI must produce the same render plan.

Suggested file name: `<source name>.muto.toml`, beside the source.

## Example

```toml
version = 1
source = "deploy-demo.mp4"          # relative to this file, or absolute

[timeline]
keep = [[0.0, 4.1], [6.0, 12.4]]    # source seconds; the gap is a cut
speed = 1.0

[frame]
crop = { x = 0, y = 0, width = 1280, height = 800 }   # source pixels

[[zoom]]
start = 6.4                          # source seconds
end = 11.3
scale = 1.4
center = { x = 0.62, y = 0.35 }      # fraction of the cropped frame
ease = 0.4                           # seconds

[export]
format = "gif"
width = 1280
fps = 25
loop = "forever"
quality = 90
```

Every table and key except `version` is optional. An empty project (`version = 1`) means "export the source unchanged with defaults".

## Fields

### Top level

| Key | Type | Default | Notes |
|---|---|---|---|
| `version` | integer | required | Must be `1`. Reject unknown versions with a clear message. |
| `source` | string | none | Path to the source. Optional when the source is given on the command line; the command line wins. |

### `[timeline]`

| Key | Type | Default | Notes |
|---|---|---|---|
| `keep` | array of `[start, end]` | whole source | Ranges of source time to keep, in seconds. |
| `speed` | float | `1.0` | Playback speed multiplier, 0.25 to 4.0. |

### `[frame]`

| Key | Type | Default | Notes |
|---|---|---|---|
| `crop` | `{x, y, width, height}` integers | full frame | Rectangle in source pixels, origin top-left, after the source's rotation transform is applied. |

### `[[zoom]]` (zero or more)

| Key | Type | Default | Notes |
|---|---|---|---|
| `start`, `end` | float | required | Source seconds. |
| `scale` | float | required | ≥ 1.0. The viewport is the cropped frame's size divided by `scale`. |
| `center` | `{x, y}` floats | `{0.5, 0.5}` | Viewport centre as a fraction (0 to 1) of the cropped frame. |
| `ease` | float | `0.4` | Seconds of transition at each end of the region. |

### `[[text]]` (reserved for a later phase)

Planned keys: `start`, `end`, `string`, `position {x, y}` (fractions of the output frame), `size` (fraction of output height), `color`. Version 1 parsers must accept and preserve these tables but may ignore them when rendering, with a warning.

### `[export]`

| Key | Type | Default | Notes |
|---|---|---|---|
| `format` | `"gif"` (later `"webp"`, `"mp4"`) | `"gif"` | |
| `width`, `height` | integer | crop size | Give one or both. See sizing rules. |
| `scale` | float | `1.0` | Alternative to `width`/`height`; it is an error to give both. |
| `fps` | float or `"source"` | see rules | |
| `loop` | `"once"`, `"forever"`, `"ping-pong"` | `"forever"` | |
| `quality` | integer 1 to 100 | `90` | |
| `encoder` | string | app default | Name of an encoder adapter. |
| `[export.advanced]` | table | empty | Encoder-specific options (for example `lossy`, `dither`, `colors`). Unknown keys are warnings, not errors. |

## Semantics

These rules define the planner. Each needs unit tests.

### Time

1. **All times in the file are on the source timeline**, in seconds from the source's first frame. Changing `speed` or `keep` never changes the meaning of any other time in the file.
2. **Keep ranges.** After validation, ranges are sorted and must not overlap. Ranges are clamped to `[0, source duration]`; a range that is empty after clamping is dropped with a warning. Touching ranges (`[0, 2], [2, 4]`) are legal and kept distinct (the GUI shows them as two segments) but plan identically to their union.
3. **Edited timeline.** Concatenating the kept ranges gives the edited timeline of duration `E`.
4. **Speed.** The output duration is `E / speed` (before ping-pong).
5. **Sampling at a fixed frame rate.** Output frame `i` has nominal output time `i / fps`. Its source time is found by mapping `i / fps * speed` on the edited timeline back through the kept ranges. The number of frames is `ceil(E / speed * fps)`, minimum 1.
6. **Choosing the source frame.** For a source time `t`, use the source frame whose display interval contains `t` (the latest frame with presentation time ≤ `t`). Never interpolate between frames.
7. **`fps = "source"`** is allowed only for GIF sources. Every source frame whose display interval intersects a kept range becomes one output frame, with its display duration clipped to the kept range and divided by `speed`.
8. **Default `fps`.** For GIF sources: `"source"`. For video: the nominal source frame rate snapped **down** to the nearest GIF-exact rate (`100/n` for integer `n ≥ 2`), capped at 50. Examples: 30 → 25, 60 → 50, 24 → 20.
9. **GIF delay quantisation.** Delays are whole centiseconds. For fixed `fps`, frame `i` gets `round((i + 1) * 100 / fps) - round(i * 100 / fps)` centiseconds, so rounding error never accumulates. For `"source"`, quantise cumulative end times the same way. After quantisation, any delay under 2 cs is raised to 2 cs. `fps` above 50 is a validation error for GIF.
10. **Ping-pong.** Applied last. For a plan of `n` frames, append frames `n-2` down to `1` (both ends excluded so neither is shown twice in a row). A plan of 1 or 2 frames is unchanged. The result loops forever.
11. **Loop.** `"forever"` and `"ping-pong"` write a loop extension with count 0. `"once"` writes no loop extension.

### Space

12. **Order of operations per frame:** source frame → rotation transform → crop → zoom viewport → scale to output size → text overlays.
13. **Crop** must lie within the source frame and have positive size.
14. **Output size.** Start from the crop size. If only `width` or only `height` is given, compute the other from the crop's aspect ratio, rounded to the nearest integer. If both are given, their aspect ratio must match the crop's within one pixel, otherwise it is a validation error (no stretching, no letterboxing). `scale` multiplies the crop size. Minimum 1×1.
15. **Zoom viewport.** At full zoom, a region's viewport is a rectangle of size `crop size / scale` centred at `center`, then shifted the minimum distance needed to lie entirely inside the crop. Its aspect ratio therefore always equals the output's.
16. **Zoom over time.** Outside all regions the viewport is the whole crop. Within a region, the viewport eases from the previous state to the region's viewport during `[start, start + ease]`, holds, and eases back to the whole crop during `[end - ease, end]`. If `2 * ease` exceeds the region length, each transition takes half the region.
17. **Adjacent regions.** If one region's `end` equals the next region's `start`, there is no ease-out and ease-in between them; instead the viewport eases directly from the first region's viewport to the second's during the first `ease` seconds of the second region.
18. **Easing function:** smoothstep, `3u² − 2u³` for `u` in 0 to 1, applied to the viewport's centre and size together.
19. **Zoom is evaluated on source time.** A region that spans a cut is simply evaluated at each planned frame's source time; nothing special happens at the cut.
20. Zoom regions must not overlap; `start < end`; `scale ≥ 1`.
21. **Pixel snapping.** The plan stores the viewport as a rectangle in source pixels with fractional coordinates. The compositor resamples; the planner does not round viewports to whole pixels.

### Validation

- Validation is a pure function returning all problems at once, each with the key path that caused it (for example `zoom[1].scale`), split into errors (cannot render) and warnings.
- Unknown keys anywhere except `[export.advanced]` are errors, to catch typos.
- Decoding then encoding a valid project file must produce a semantically identical project (round-trip test). Comment and formatting preservation is not required.

## Edge cases that need explicit tests

- Empty project on a video source and on a GIF source.
- A keep range ending past the source duration.
- A single kept range shorter than one output frame.
- `speed = 4` with a low `fps` so several source frames are skipped; `speed = 0.25` so source frames repeat.
- A variable-delay GIF with `fps = "source"`, a cut in the middle of one frame's display interval, and `speed = 2`.
- A GIF source frame with a 0 or 1 cs delay.
- Ping-pong with 1, 2 and 3 frames.
- Rates that do not divide evenly (`fps = 30` requested for GIF: accepted, produces delays alternating 3, 3, 4 cs; total duration error under 1 cs).
- A zoom region whose viewport would leave the crop (centre near an edge).
- Adjacent zoom regions; a region shorter than twice its ease; a region spanning a cut.
- `width` and `height` both given with a mismatched aspect ratio.
