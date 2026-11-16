# Bake-off

`just bakeoff` renders a 4-second clip from each file in `samples/` with every installed encoder and writes `.llm/bakeoff/index.html` (side by side), `report.md` and `results.json`. Frames are extracted once per clip through AVFoundation, so every encoder gets the same sRGB pixels, with rotation and HDR tone mapping already applied.

This page records the measurements from 2026-11-14 on the owner's samples. Visual quality is the owner's call and is not recorded here.

Tools: gifski 1.34.0 at quality 90, gifsicle 1.98, ffmpeg 9.0.2 (palettegen and paletteuse; SVT-AV1 at CRF 30), img2webp, ImageIO on macOS 26.6.

## Clips

| Clip | Source | Output size | Rate |
|---|---|---|---|
| film | `huge.mp4`, concert footage with a strong gradient | 640x360 | 25 |
| meme1 | `meme1.mp4` | 640x360 | 25 |
| meme2 | `meme2.mp4` | 640x360 | 30 |
| iphone | `iphone.mov`, HDR, rotated, hand-held | 360x640 | 30 |
| screen | `screen-recording.mp4`, variable frame rate | 960x567 | 30 |

## File size, in kB

| Encoder | film | meme1 | meme2 | iphone | screen |
|---|---:|---:|---:|---:|---:|
| AVIF (SVT-AV1) | 105 | 473 | 240 | 263 | 368 |
| WebP lossy q75 | 1,023 | 2,195 | 1,021 | 1,866 | 1,442 |
| GIF gifski | 5,130 | 11,248 | 6,133 | 6,213 | 4,742 |
| GIF ImageIO | 6,907 | 10,012 | 5,899 | 8,710 | 3,979 |
| GIF ImageIO + gifsicle lossy 80 | 6,122 | 9,767 | 5,179 | 6,458 | 3,146 |
| GIF ffmpeg, one palette | 10,740 | 15,217 | 10,390 | 13,970 | 7,182 |
| GIF ffmpeg, palette per frame | 10,952 | 16,188 | 11,777 | 13,239 | 23,511 |
| WebP lossless | 14,923 | 24,718 | 13,095 | 22,752 | 9,036 |
| APNG | 19,493 | 32,212 | 21,473 | 28,398 | 33,852 |

## Encode time

For a 4-second clip: gifski about 1 s, ImageIO about 1 s, ffmpeg 2 to 5 s (up to 11 s with a palette per frame), lossy WebP about 2 s, AVIF under 0.5 s, lossless WebP and APNG 8 to 19 s. A gifsicle pass adds 2 s, or 8 to 12 s with `--lossy`.

## Frame rate, gifski, in kB

| Clip | 30 fps | 25 fps | 20 fps |
|---|---:|---:|---:|
| iphone (59.97 fps source) | 6,213 | 5,306 | 4,360 |
| screen (60 fps nominal source) | 4,742 | 4,405 | 4,171 |

Size falls roughly in proportion to frame count on camera footage, and much less on a screen recording, where most frames barely differ. Whether 25 fps shows judder against 30 and 20 needs to be judged by eye in `index.html`.

## What the numbers say

- **Format matters far more than the GIF encoder.** Lossy WebP is 3 to 7 times smaller than the best GIF, and AVIF 13 to 50 times smaller.
- **Among GIF encoders, gifski and ImageIO are close on size.** gifski is smaller on two clips, ImageIO on three. Any difference between them is one of quality, not size.
- **ffmpeg's palette GIFs are the largest** on every clip, 1.5 to 2 times gifski.
- **A gifsicle pass does not help gifski output**; it makes it larger. It trims ImageIO output by 2% to 26%.
- **Lossless formats lose to GIF on size** for this content. APNG and lossless WebP are not worth supporting for video sources.
- **GIF at this size costs 1 to 3 MB per second.** A 1 GB output is roughly 6 to 15 minutes at 640 pixels wide.

## GIF quality ranked by the owner

Ranked by eye with names and sizes hidden, on the page `just bakeoff-rank` opens. 1 is best. Some neighbours were close, but in nearly every clip the last was clearly worse than the first.

| Clip | ffmpeg palette per frame | ffmpeg one palette | gifski q90 | ImageIO |
|---|---:|---:|---:|---:|
| film | 1 | 2 | 4 | 3 |
| meme1 | 1 | 3 | 2 | 4 |
| meme2 | 1 | 2 | 3 | 4 |
| iphone | 2 | 1 | 3 | 4 |
| screen | 2 | 3 | 1 | 4 |

- **ImageIO is last on four clips of five.** It is not good enough to be the shipping encoder.
- **The ffmpeg GIFs rank highest on camera footage, at about twice gifski's size.** The comparison is not at equal size: gifski at quality 90 gives up some quality to save bytes.
- **gifski wins on the screen recording**, at a fifth of the size of the ffmpeg GIF ranked second.

### Second round, with gifski at quality 100

Ranked again from scratch, with letters and starting order drawn at random in every section.

| Clip | gifski q100 | ffmpeg palette per frame | ffmpeg one palette | gifski q90 | ImageIO |
|---|---:|---:|---:|---:|---:|
| film | 1 | 2 | 3 | 4 | 5 |
| meme1 | 1 | 4 | 3 | 2 | 5 |
| meme2 | 1 | 3 | 2 | 4 | 5 |
| iphone | 3 | 1 | 2 | 4 | 5 |
| screen | 4 | 2 | 3 | 1 | 5 |

- **ImageIO is last on every clip.**
- **gifski at quality 100 is first on three of the four camera clips**, at 75% to 80% of the size of the ffmpeg GIFs it beats. gifski is the better encoder per byte, not only the smaller one.
- **The two ffmpeg strategies trade places** between rounds and clips. Neither is reliably ahead of the other.
- **On the screen recording, gifski at quality 90 is first in both rounds** and quality 100 is fourth, so the differences there are probably too small to rank reliably.

Sizes for gifski at quality 100, in kB: film 8,400; meme1 13,000; meme2 8,800; iphone 10,200; screen 7,400.

### Muto's own encoder against gifski, both at quality 90

Two cards per clip, with letters and positions drawn at random for each clip. The owner could pause and step both
images together. His note: very close, and on no clip was he certain the first was better than the second.

| Clip | Preferred | Muto (kB) | gifski (kB) | Muto's size against gifski |
|---|---|---:|---:|---:|
| film | gifski | 5,997 | 5,130 | +17% |
| meme1 | gifski | 11,505 | 11,200 | +3% |
| meme2 | gifski | 6,361 | 6,100 | +4% |
| iphone | Muto | 7,743 | 6,200 | +25% |
| screen | gifski | 3,379 | 4,700 | -28% |
| talk | Muto | 6,731 | 6,273 | +7% |
| dark | Muto | 5,175 | 3,954 | +31% |

- **Quality is a tie**: four clips to gifski, three to Muto, none with confidence.
- **Muto's files total 8% more** across the seven clips. Three clips are over the 15% target set for the spike: film, iphone and dark.
- The clips are the film, meme, iphone and screen clips above, plus `talk` (one person, a slow zoom, a patterned
  background) and `dark` (a dark animated scene).

### Tuning Muto's encoder after that comparison

The bake-off tool now measures every GIF against its source frames (`frames measure`), after averaging 2x2 blocks so
that dithering is judged as the eye sees it:

- **Closeness** in decibels (PSNR). Higher is closer to the source.
- **Temporal error** in colour levels: how far the change between consecutive GIF frames strays from the change in
  the source. Lower means less flicker and less lag.

These numbers guard against regressions. They do not replace looking: ImageIO scores well on closeness and was
ranked last by eye on every clip, because banding in a gradient is a small numeric error.

As compared above, Muto at quality 90 measured 1.4 to 2.3 dB closer than gifski at quality 90 on every clip, so it
had quality to trade for size. The trade is one number: how far a pixel may drift from the colour it was last drawn
from before it is redrawn. This trial set it to 6 levels at quality 90 (was 5) and 2 at quality 100 (was 0).

| Clip | Muto q90 (kB) | gifski q90 (kB) | Closeness, Muto against gifski | Muto q100 (kB) | gifski q100 (kB) | Closeness, Muto against gifski |
|---|---:|---:|---:|---:|---:|---:|
| film | 5,551 | 5,130 | +0.7 dB | 8,237 | 8,426 | +0.8 dB |
| meme1 | 10,881 | 11,248 | +1.1 dB | 14,167 | 13,033 | +0.9 dB |
| meme2 | 6,065 | 6,133 | +0.8 dB | 7,850 | 8,756 | +0.4 dB |
| iphone | 7,163 | 6,213 | +0.9 dB | 10,999 | 10,199 | +1.0 dB |
| screen | 3,277 | 4,742 | +1.2 dB | 4,238 | 7,361 | -4.6 dB |
| talk | 5,903 | 6,273 | +1.1 dB | 11,011 | 11,180 | +0.7 dB |
| dark | 4,991 | 3,954 | +1.5 dB | 6,145 | 5,934 | +0.7 dB |
| Total | 43,831 | 43,693 | | 62,647 | 64,889 | |

- **Total size in this trial equals gifski's at quality 90 and is 3% under it at quality 100**, with Muto measuring closer to
  the source on every clip but one.
- **The screen recording at quality 100** is the exception: Muto's file is 42% smaller and measures 4.6 dB further
  from the source. At 50 dB the difference should not be visible, but it has not been checked by eye.
- **The dark clip is still 26% larger than gifski's** at quality 90, and iphone 15% larger.
- Temporal error is lower than gifski's on every clip at quality 90.

The owner then compared the trial's quality 90 files with gifski's by eye, blind as before:

| Clip | Preferred at 5 levels | Preferred at 6 levels |
|---|---|---|
| film | gifski | gifski |
| meme1 | gifski | gifski |
| meme2 | gifski | gifski |
| iphone | Muto | Muto |
| screen | gifski | gifski |
| talk | Muto | gifski |
| dark | Muto | Muto |

- **At 6 levels gifski was preferred on five clips of seven**, against four of seven at 5 levels. One clip, talk,
  changed sides. Muto kept only the two clips where its file is much the larger.
- **Quality 90 is back at 5 levels.** Its files are the ones in the first table of this section: 46,891 kB in
  total, 7% more than gifski's. Film (+17%), iphone (+25%) and dark (+31%) are over the 15% target.
- **Quality 100 stays at 2 levels**, with the sizes in the table above. It has not been compared by eye.
- The measurements did not predict this: at 6 levels Muto still measured closer to the source than gifski on
  every clip. Closeness on 2x2 averages does not capture what the owner sees.

Tried and discarded, because each made the size for a given closeness worse: redrawing a pixel when its
neighbourhood's average moved, to ignore camera noise; keeping a full LZW table while it still compressed well.

### Frame rate

For a 60 fps source, the iphone clip was ranked 30, 25, 20 in both rounds. The screen recording was ranked 20, 30, 25 and then 25, 30, 20, which says the rates are hard to tell apart there. The rule 8 ceiling stays at 30.

## Finder and Quick Look

Checked by the owner on macOS 26, on an M1 Ultra.

| Format | Finder thumbnail | Quick Look |
|---|---|---|
| GIF | Yes | Animates |
| WebP lossy | Yes | Animates smoothly |
| WebP lossless | Yes | Animates, but slowly |
| APNG named `.png` | Yes | Animates |
| APNG named `.apng` | No | Nothing: macOS has no type for the extension |
| AVIF | No, a generic icon | Animates, but slower and less smooth than the file's 25 fps |

The AVIF file's own timing is correct (100 frames of 40 ms), and Firefox plays it at full speed. The likely cause, not confirmed, is software AV1 decoding: Apple chips before the M3 have no hardware AV1 decoder.

## Slack

Uploaded by the owner to a channel in the Slack desktop app, using the meme1 clip (640x360, 4 s).

| File | Size | In the channel |
|---|---:|---|
| GIF (ffmpeg one palette, gifsicle lossy) | 14.8 MB | Animates |
| WebP lossy | 2.2 MB | Still frame; animates after a click opens it |
| WebP lossless | 24.7 MB | A file attachment labelled WebP, no preview |
| WebP lossless (screen clip) | 9.0 MB | Still frame; animates after a click opens it |
| APNG named `.png` | 32.2 MB | Still frame, and still after a click |
| APNG named `.apng` | 32.2 MB | A file attachment labelled Binary |
| AVIF | 0.5 MB | A file attachment labelled Binary |

GIF is the only format that animates in a Slack channel without a click. The 24.7 MB WebP lost its preview because of its size, not because it is lossless. The iPhone app behaves the same way for WebP: a still frame in the channel, animation after a tap.

A 128x128 APNG under 128 kB is accepted as a custom emoji and animates in the upload dialog, but is a still image everywhere it is used: in a message, as a reaction and in the hover popup, on desktop and on iPhone. Animated Slack emoji have to be GIF.

## GitHub

Dragged by the owner into an issue description and viewed in the preview.

| File | Result |
|---|---|
| GIF | Animates at the right speed |
| WebP lossy | Animates at the right speed |
| APNG named `.png` (128x128) | Animates |
| AVIF | Rejected: "File type .avif not supported" |

## Discord

Uploaded by the owner in the Discord desktop app. The iPhone app behaved the same way for every file.

| File | Result |
|---|---|
| GIF | Animates in the channel and when opened |
| WebP lossy | Animates in the channel and when opened |
| AVIF | Animates in the channel and when opened |
| APNG named `.png` (128x128) | Animates in the upload preview; a still image once sent, even when opened |

## GitLab

Uploaded by the owner to an issue.

| File | Result |
|---|---|
| GIF | Animates |
| WebP lossy | Animates |
| APNG named `.png` (128x128) | Animates |
| AVIF | Uploads, but is shown as a link; it animates in the browser tab the link opens |

## Summary across destinations

| Format | Finder and Quick Look | Slack channel | Slack emoji | GitHub | GitLab | Discord |
|---|---|---|---|---|---|---|
| GIF | Animates | Animates | Animates | Animates | Animates | Animates |
| WebP lossy | Animates | After a click | Not tried | Animates | Animates | Animates |
| APNG | Animates | Never | Still image | Animates | Animates | Still image |
| AVIF | Plays slowly, no thumbnail | Binary file | Not tried | Rejected | A link, not shown inline | Animates |

## WebP quality on a gradient

At `-q 75` the film clip's background gradient breaks into visible blocks. The same 100 frames at other settings:

| Setting | Size (kB) | Encode time |
|---|---:|---:|
| `-q 75 -m 4` | 1,023 | 1 s |
| `-q 90 -m 4` | 1,976 | 3 s |
| `-q 90 -m 4 -sharp_yuv` | 2,014 | 3 s |
| `-q 90 -m 6` | 1,933 | 110 s |
| `-q 95 -m 4` | 3,089 | 2 s |
| `-q 100 -m 4` | 4,423 | 3 s |

For comparison, gifski writes this clip in 5,130 kB and AVIF in 105 kB. Method 6 is not worth its time. The owner's judgement: 75 is poor, 90 is much better but still shows some blocking, 95 shows a little, and 100 is clean. The three 90 variants look alike. Footage with a smooth dark gradient therefore needs 95 to 100, where WebP is 60% to 86% of the gifski GIF's size.

## Decided by the owner

- GIF is the primary output.
- Lossy WebP is a planned second output.
- AVIF follows WebP: its size is compelling and it plays in browsers and Discord, though GitHub rejects it and Slack does not show it.
- APNG and lossless WebP are dropped.

## Open for the owner

- Is ImageIO's quality acceptable next to gifski's on the film and meme clips? The film clip's gradient is the hardest case.
- Which of 30, 25 and 20 fps looks right for a 60 fps source?
- Is lossy WebP or AVIF worth adding as an output, given where the files will be shared?
