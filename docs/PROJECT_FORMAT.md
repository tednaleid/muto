# Project model and file format (version 1)

A project fully describes an edit of one source. Given the same source and project, `muto render` and the GUI must produce the same render plan.

This document defines the project's fields and the planner's rules. The file on disk is TOML, read and written by a small reader and writer in Core that cover the parts of TOML a project uses; dates and times are refused. The file's extension is `.muto`, and the app offers the source's name with it. The app writes `source` as the source's name when the file is saved in the source's folder, and as its whole path otherwise.

Not read yet: `encoder` and `[export.advanced]` are read past with a warning. A written file spells out its settings even where they are the defaults.

## Example

```toml
version = 1
source = "deploy-demo.mp4"          # relative to this file, or absolute

[timeline]
segments = [[0.0, 4.1], [6.0, 12.4]]    # source seconds; the gap is a cut
speed = 1.0

[frame]
crop = { x = 0, y = 0, width = 1280, height = 800 }   # source pixels

[[zoom]]
start = 6.4                          # source seconds
end = 11.3
scale = 1.4
center = { x = 0.62, y = 0.35 }      # fraction of the crop
ease = 0.4                           # seconds

[caption_style]
size = 0.1                           # fraction of the output's height
color = "#FFE000"

[[captions]]
start = 1.0                          # source seconds
end = 3.5
text = "Deploying to production"

[[captions]]
start = 6.0
end = 8.0
text = "Done"
y = 0.1                              # this caption only: near the top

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
| `segments` | array of `[start, end]` | whole source | Ranges of source time to keep, in seconds. |
| `speed` | float | `1.0` | Playback speed multiplier, 0.25 to 4.0. |

### `[frame]`

| Key | Type | Default | Notes |
|---|---|---|---|
| `crop` | `{x, y, width, height}` integers | full frame | Rectangle in source pixels, origin top-left, after the source's rotation transform is applied. |

### `[[zoom]]` (zero or more)

| Key | Type | Default | Notes |
|---|---|---|---|
| `start`, `end` | float | required | Source seconds. |
| `scale` | float | required | ≥ 1.0. The viewport is the crop's size divided by `scale`. |
| `center` | `{x, y}` floats | `{0.5, 0.5}` | Viewport center as a fraction (0 to 1) of the crop. |
| `ease` | float | `0.4` | Seconds of transition at each end of the region. |

### `[caption_style]`

The position, size and color of every caption that does not set its own.

| Key | Type | Default | Notes |
|---|---|---|---|
| `x`, `y` | floats | `0.5`, `0.9` | The center of the text, as fractions (0 to 1) of the output frame from its top left. |
| `size` | float | `0.08` | The height of the text as a fraction of the output's height, 0.02 to 0.5. |
| `color` | string | `"#FFFFFF"` | The color of the letters, written `#RRGGBB`. |

### `[[captions]]` (array of tables)

| Key | Type | Default | Notes |
|---|---|---|---|
| `text` | string | required | May hold line breaks. |
| `start`, `end` | float | required | Source seconds. |
| `x`, `y`, `size`, `color` | as in `[caption_style]` | the caption style | Each, when given, replaces the caption style for this caption. |

The font and the outline are not fields: every caption is bold system text with an outline that is black or white, whichever has the higher contrast ratio with the letters.

### `[export]`

| Key | Type | Default | Notes |
|---|---|---|---|
| `format` | `"gif"` | `"gif"` | Other formats are added only if adopted after the bake-off. |
| `width`, `height` | integer | crop size | Give one or both. See sizing rules. |
| `scale` | float | `1.0` | Alternative to `width`/`height`; it is an error to give both. |
| `fps` | float or `"source"` | see rule 8 | |
| `loop` | `"none"`, `"forever"`, `"palindrome"` | `"forever"` | |
| `quality` | integer 1 to 100 | `90` | |
| `encoder` | string | app default | Name of an encoder adapter. |
| `[export.advanced]` | table | empty | Encoder-specific options (for example `lossy`, `dither`, `colors`). Unknown keys are warnings, not errors. |

## Semantics

These rules define the planner. Each needs unit tests.

### Time

1. **All times in a project are source times**, in seconds from the source's first frame. Changing `speed` or `segments` never changes the meaning of any other time in the project.
2. **Segments.** After validation, segments are sorted and must not overlap. Segments are clamped to `[0, source duration]`; a segment that is empty after clamping is dropped with a warning. Touching segments (`[0, 2], [2, 4]`) are legal and kept distinct (the GUI shows them as two segments) but plan identically to their union.
3. **Edited time.** Laying the segments end to end gives the edited timeline of duration `E`.
4. **Speed.** The output duration is `E / speed` (before palindrome).
5. **Sampling at a fixed frame rate.** Output frame `i` has nominal output time `i / fps`. Its source time is found by mapping the edited time `i / fps * speed` back through the segments. The number of frames is `ceil(E / speed * fps)`, minimum 1.
6. **Choosing the source frame.** For a source time `t`, use the source frame whose display interval contains `t` (the latest frame with presentation time ≤ `t`). Never interpolate between frames. This holds for sources with uneven frame times.
7. **`fps = "source"`** is allowed only for GIF sources. Every source frame whose display interval intersects a segment becomes one output frame, with its display duration clipped to the segment and divided by `speed`. Touching segments are joined first, so a frame displayed across the join stays one frame. A source frame stored with a delay of 0 or 1 centisecond lasts 10 centiseconds, which is how browsers show it.
8. **Default `fps`.** For GIF sources: `"source"`. For video: the nominal source frame rate divided by the smallest whole number that gives 30 fps or less, so that source frames are skipped evenly. Examples: 60 → 30, 30 → 30, 24 → 24, 120 → 30. The ceiling of 30 is provisional until milestone M2.
9. **Delay quantization** depends on the output format, through a timing model with a delay unit and a minimum delay.
   - For fixed `fps` and delay unit `u` seconds, frame `i` gets `round((i + 1) / (fps * u)) - round(i / (fps * u))` units, so rounding error never accumulates. For `"source"`, quantize cumulative end times the same way.
   - After quantization, any delay under the format's minimum is raised to the minimum.
   - GIF: the unit is 1 centisecond and the minimum is 2 centiseconds. `fps` above 50 is a validation error for GIF.
10. **Palindrome.** Applied last. For a plan of `n` frames, append frames `n-2` down to `1` (both ends excluded so neither is shown twice in a row). A plan of 1 or 2 frames is unchanged. The result loops forever.
11. **Loop.** `"forever"` and `"palindrome"` loop without end. `"none"` plays one time and stops. In GIF, looping without end is a loop extension with count 0, and playing once is no loop extension.

### Space

12. **Order of operations per frame:** source frame → rotation transform → crop → viewport → scale to output size → captions.
13. **Crop** must lie within the source frame and have positive size.
    - Every number in a project is finite; `nan` and `inf` are errors where they are. The segments must keep some part of the source. An output is at most 65535 pixels along a side, which is the most a GIF can have.
14. **Output size.** Start from the crop size. If only `width` or only `height` is given, compute the other from the crop's aspect ratio, rounded to the nearest integer. If both are given, their aspect ratio must match the crop's within one pixel, otherwise it is a validation error (no stretching, no letterboxing). `scale` multiplies the crop size. Minimum 1×1.
15. **A zoom region's viewport.** At full zoom, it is a rectangle of size `crop size / scale` centered at `center`, then shifted the minimum distance needed to lie entirely inside the crop. Its aspect ratio therefore always equals the output's.
16. **Viewport over time.** Outside all zoom regions the viewport is the whole crop. Within a region, the viewport eases from the previous state to the region's viewport during `[start, start + ease]`, holds, and eases back to the whole crop during `[end - ease, end]`. If `2 * ease` exceeds the region length, each transition takes half the region.
17. **Adjacent regions.** If one region's `end` equals the next region's `start`, there is no ease-out and ease-in between them; instead the viewport eases directly from the first region's viewport to the second's during the first `ease` seconds of the second region.
18. **Easing function:** smoothstep, `3u² − 2u³` for `u` in 0 to 1, applied to the viewport's center and size together.
19. **The viewport is evaluated on source time.** A zoom region that spans a cut is simply evaluated at each planned frame's source time; nothing special happens at the cut.
20. Zoom regions must not overlap; `start < end`; `scale ≥ 1`; `center` is from 0 to 1 in x and in y, and when given has both; `ease ≥ 0`. A region that lies outside the source, and one whose viewport has fewer source pixels than the output is wide, are warnings.
21. **Pixel snapping.** The plan stores the viewport as a rectangle in source pixels with fractional coordinates. The compositor resamples; the planner does not round viewports to whole pixels.

### Captions

22. **When a caption is shown.** A caption is drawn on every output frame whose source time is at or after its `start` and before its `end`. Like a zoom region it is evaluated on source time, so a caption that spans a cut is shown in the kept parts on either side, and one that lies wholly in a cut is never shown.
23. **Style.** A caption's `x`, `y`, `size` and `color` are its own where given and the caption style's otherwise.
24. **Position and size are fractions of the output frame**, measured after the crop and the scale to the output size, so a caption keeps its place and its share of the frame when either changes.
25. **Drawing.** The text is centered on its position, with its lines centered. A line wider than 0.9 of the frame's width is wrapped. Text that would reach past an edge of the frame is moved the least distance that brings it, and its outline, inside. Captions shown together are drawn in the project's order, later ones over earlier.
26. Captions may overlap in time. `start < end`. A caption wholly outside the source, or with no text, is a warning and draws nothing.

### Validation

- Validation is a pure function returning all problems at once, each with the key path that caused it (for example `zoom[1].scale`), split into errors (cannot render) and warnings.
- Unknown keys anywhere except `[export.advanced]` are errors, to catch typos.
- Decoding then encoding a valid project file must produce a semantically identical project (round-trip test). Comment and formatting preservation is not required.

## Edge cases that need explicit tests

- Empty project on a video source and on a GIF source.
- A segment ending past the source duration.
- A single segment shorter than one output frame.
- `speed = 4` with a low `fps` so several source frames are skipped; `speed = 0.25` so source frames repeat.
- A video source with uneven frame times, sampled at a fixed `fps`.
- A variable-delay GIF with `fps = "source"`, a cut in the middle of one frame's display interval, and `speed = 2`.
- A GIF source frame with a 0 or 1 cs delay.
- Palindrome with 1, 2 and 3 frames.
- Rates that do not divide evenly into the delay unit (`fps = 30` for GIF: accepted, produces delays alternating 3, 3, 4 cs; `fps = 24`: a mix of 4 and 5 cs; total duration error under 1 cs).
- A zoom region whose viewport would leave the crop (center near an edge).
- Adjacent zoom regions; a region shorter than twice its ease; a region spanning a cut.
- `width` and `height` both given with a mismatched aspect ratio.
