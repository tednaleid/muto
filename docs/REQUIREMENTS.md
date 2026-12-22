# Requirements

Product name: **Muto**. CLI command: `muto`. Terms in bold in `GLOSSARY.md` are used here with those meanings.

## 1. Purpose

Open a video or an existing GIF, edit part of it, and export an animated image, with the polish of a good native Mac utility. Typical uses are turning a few seconds of a downloaded video into a meme or a clip to share, and tidying a screen recording. GIF Brewery 3 used to do this; it is Intel-only and unmaintained.

It is a personal tool first. It is open source under the MIT license and distributed outside the App Store, whose rules leave no room for opening a YouTube video (F22).

### Non-goals

- Screen recording or capture of any kind.
- Cloud storage, syncing, sharing links, accounts.
- Overlays other than captions (no images, shapes, stickers).
- Audio in the output. The app plays a source's sound in the preview (F2); an export has none, and nothing about sound is kept in a project.
- Being the default app for any file type.
- Presets named after a destination (GitHub, Slack).
- A size limit that searches for settings to fit under it. The size readout says how large the output will be, and the user changes the settings.

## 2. Inputs and outputs

| | Supported | Later |
|---|---|---|
| Source | Video that AVFoundation opens: MP4, M4V and MOV (H.264, HEVC, ProRes), MPEG-1 and MPEG-2 (`.mpg`, `.mpeg`), 3GP and DV. GIF. | Sources AVFoundation cannot open (WebM, MKV) |
| Output | GIF | Lossy animated WebP, then animated AVIF. See `docs/bakeoff.md` for where each format plays. |

A source that cannot be opened produces a clear error naming the reason.

When no output name is given, the file extension is the one macOS viewers recognize for the format.

Defaults with no edits: same pixel size as the source, same playback speed, loop forever, frame rate as given by rule 8 of the format doc. Exporting immediately after opening must produce a sensible file.

## 3. Features

IDs are for reference in milestones.

### Editing

- **F1 Open** a GIF or video by Finder "Open With", drag onto the Dock icon, drag onto the window, File > Open, or a CLI argument. Each source has a window of its own, with its own edit, playback and export. A file that is already open brings its window to the front. Otherwise a file opens in a window that has nothing open, the window it was dropped on first, or in a new window; an edit that is open is never replaced. A subtitle file is added to the edit in the window it was dropped on, or the front one. File > New Window (⌘N) opens a window with nothing in it. A launch starts with one window, and windows from the last run are not brought back.
- **F2 Play and scrub.** Play/pause, frame step, scrub by dragging the playhead. Playback shows the edit as it will export (see section 5). A source with sound is heard during playback: the sound follows the kept segments, plays at the project's speed with its pitch kept, and is silent while a palindrome runs backward and while scrubbing or stepping. A speaker button in the transport row turns it off and on, with a volume slider shown on hover; both settings are kept between launches. The shuttle keys change playback's speed and direction: L plays forward and J backward, a further press of the same key doubles the speed up to 4 times, the other key starts its direction at the output's own speed, and K stops, or plays forward at the output's own speed when nothing plays. Backward frames are sought one at a time, so backward playback passes over the frames it cannot render in time. A plan that loops goes on from its other end in either direction. The speed is shown in the transport row when it is not the output's own, and sound is heard only at the output's own speed, forward.
- **F3 Trim** the start and end.
- **F4 Segments.** A blade tool splits the segment under the playhead. A segment can be selected and deleted, leaving a cut; either edge of a segment can be dragged to trim it.
- **F5 Speed.** A single multiplier for the whole project, 0.25x to 4x, default 1x.
- **F6 Frame rate** of the output, or "source" to keep a GIF source's own frames and delays.
- **F7 Loop mode:** none (plays one time and stops), forever, palindrome (forward then backward, forever).
- **F8 Crop** to a rectangle of the source, optionally locked to an aspect ratio.
- **F9 Zoom regions.** Over a range of source time, show a smaller viewport of the crop, easing in and out. The output size and aspect ratio never change. Several regions may exist; adjacent regions with different viewports produce a pan.
- **F10 Output size** by width, height or percentage, preserving aspect ratio. When the output size changes, the window resizes so the preview shows one output pixel per screen pixel, or as near as the screen allows; the user may then resize it freely. A window with more room than the output needs enlarges the output to fill it, unless the user chooses to keep it at full size, which shows it in the middle and never larger. The choice is made with the scale pill on the preview, the View menu or ⌘0.
- **F11 Quality** 1 to 100. It is the one control over how the encoder trades size for looks.
- **F12 Captions:** text with a range of source time, position, size and color. Captions can be imported from an SRT subtitle file: each entry becomes an ordinary caption, with its formatting tags removed. They can also be imported from YouTube's json3 captions, which give a time for each word: each word becomes an ordinary caption that starts when the word is said and ends where the next word starts, or where its line of captions ends when that is sooner, so one word is on show at a time. A json3 file named with a language, as in `talk.en.json3`, goes with the video named `talk`. Which of YouTube's tracks has a true time for each word, and how to fetch it, is in [word-captions.md](./word-captions.md). The app offers the import when a file with the source's name and the extension `.srt` lies beside the source. An entry that is the same in its text, its time and every other part as a caption already there is left out, so importing a file twice adds nothing, and a notice says so when nothing was added; a caption changed since it was imported is no longer the same, and its entry is added again. An SRT file that the user opens with Open, opens with Muto from Finder, or drops on the window or the Dock icon is imported without a question: into the source that is open, or with none open into the one video or GIF with its name in its folder, which is opened first. With none open and no such file, or more than one, it is an error that says so. With several captions selected, dragging one of them in the preview puts the center of every selected caption where that one's center goes, as one undo step, so all can be moved to one place together. A triple-click on a caption's bar in the caption track selects every caption, as ⌘A does. The row with a caption's text, size and color is under the preview for as long as the text tool is chosen, so that selecting a caption moves nothing in the window; with no caption selected its controls are disabled.

### Feedback

- **F13 Size estimate** shown at all times, updating as settings change, replaced by the exact size once a full encode of the current settings has finished.
- **F14 GIF preview.** The main viewer shows the real encoded output when the user asks for it and it is ready (section 5).

### Export

- **F15 Export** through a save panel, **Copy** to the clipboard, and **drag out** of a thumbnail. Nothing is written to a place of the user's until the user confirms a destination. Copy keeps one file of the copied output in the system's temporary folder, replaced by the next copy, because an app such as Slack makes a still picture of a pasted GIF's bytes and keeps a pasted file as it is.
- **F18 The window as a document.** The title bar shows the name of the project file, or of the source when the edit has none, with the file's icon to drag and the menu of the folders it is in. The close button is marked while the edit has changes that are in no project file and no exported output. Before those changes are lost, by closing the window or quitting, the app asks whether to save them; on quitting it asks for each window that has such changes. File > Open Recent lists the files opened lately.
- **F19 Notices.** What went wrong, a warning, or an export that ended is shown in a notice over the bottom of the preview, which stays until it is dismissed or another takes its place. A warning (a project file's unused key, subtitle entries left out) does not look like an error. The notice of an export has a button that shows the file in Finder.
- **F20 Settings.** The Settings window (⌘,) keeps between launches: whether the preview enlarges the output to fill the window, which the scale pill and ⌘0 also change; the frame rate, quality and loop mode that a source opened without a project file starts with; the size, color and position of that edit's caption style; and whether subtitles found beside a source are offered. It changes nothing in the edit that is open, and a project file keeps its own values.
- **F22 Open a YouTube video.** The empty window has a field that takes a link to a YouTube video, or its id. File > Open Link (⌘L) goes to that field, in a window with nothing open or a new one, and puts in it a link that has been copied. A link dropped on a window opens its video too. The video is fetched into the Muto folder in Movies as an MP4 of AAC sound and the largest picture there is up to the size chosen in Settings: 720 pixels on the shorter side unless changed, or 1080, 1440 or 2160. The picture is H.264 up to 1080 and VP9 above that, on a Mac that has a decoder for it. The file is named for the video's title and id, and for the size when it is not 720, so that one video fetched up to two sizes is two files, and opens like any other file in a window with nothing open or a new one. A video fetched before is opened from that folder without fetching, and one that is open in a window brings that window forward. Choosing a fetched video from the recent files when its file is gone fetches it again, up to the size now chosen. The empty window names the video as soon as its title is known and shows how far the fetch has got, with a button that stops it, as closing the window does. When the video has YouTube's own captions with a time for each word, they are kept beside it and offered as subtitles are. For some videos YouTube lists its captions only to a program that runs its JavaScript, which Muto does not do, so those open without captions. `muto fetch <link> [--size 1080]` does the fetch alone and prints the paths. Fetching needs a build that is not sandboxed, and is done by yt-dlp (see `DEPENDENCIES.md`).
- **F21 Help.** Muto Help in the Help menu (⌘?) opens one window that says what each tool does and lists the keyboard shortcuts.
- **F17 Project file.** The complete edit can be saved to and loaded from a file (see `PROJECT_FORMAT.md`). Save Project (⌘S) writes to the file the edit was opened from or last saved to, without asking, as a Mac app's Save does; an edit with no such file is asked for a destination, with `<source name>.muto` beside the source offered. Save Project As (⇧⌘S) always asks. Opening a project file opens the source it names with its edit; when the file or its source cannot be used, what is open stays as it was and every problem is shown.

## 4. GUI

A design canvas with mockups exists at https://claude.ai/artifact/AiiL8pNhREao42ysqwTfrF (direction "A · Compact" and its state artboards are the chosen design; B and C were not chosen). The description below is authoritative if the link is unavailable. It describes the finished window; `MILESTONES.md` says which parts each milestone builds.

### Window layout

One window per source, dark appearance, top to bottom:

1. **Title bar:** file name centered; source facts on the right (pixel size, frame rate, duration).
2. **Preview:** fills all remaining space, with a margin of 4 points kept clear around the frame so that the handles of the crop and zoom tools can be taken hold of at the frame's edges. A small status pill in its bottom-left corner reads "GIF preview" while the GIF preview is on show and "Source preview" while the source preview is. While the output is encoded it reads "Source preview · estimating GIF size", or "Source preview · encoding GIF 61%" when the GIF preview has been asked for. A click on it switches between the two, as do G and the View menu's "Show GIF Preview" and "Show Source Preview". The pill fades a moment after what it says changes and comes back when the pointer moves over the preview; it stays on show while an encode that was asked for runs. A second pill, in the preview's top-left corner, gives the scale the output is shown at as a percentage, as in "75%" or "100%". It comes up for a moment when the user changes that scale by resizing the window or enlarging the preview, and when the pointer moves over the preview, and not of itself when a file opens or the window is fitted to the output. A click on it switches between enlarging the output to fill the window and keeping it at full size.
3. **Toolbar** (one slim row):
   - Left: tools. Select (A), Blade (B), Crop (C), Text (T), Zoom (Z). The active tool is highlighted.
   - Center: play/pause and a monospaced timecode "current / total".
   - Right: size readout ("2.3 MB" when it is the encoded output's size, "≈ 2.0 MB" when it is an estimate), settings toggle (sliders icon), Export… button (accent color).
4. **Timeline:** a time ruler; a caption track and a zoom track (each present once it has content or the user adds to it); a filmstrip track of thumbnails of the whole source, on which each segment has a frame with a grabber at each end and each cut is dimmed and without color; a playhead spanning the tracks. A one-line hint under the tracks describes the selection ("Segment 2 of 3 selected · 1.9 s · ⌫ to delete").

### Settings panel

- A floating panel over the right side of the preview. It does not resize the preview.
- **It is a plain toggle:** the sliders icon or ⌘I shows it, the same again hides it. Pointer position never shows or hides it. The app remembers whether it was open.
- Contents, top to bottom: Size, Frame rate, Speed (with resulting duration), Loop, Quality, then a footer with a drag-out thumbnail, the size and a Copy GIF to Clipboard button.

### Timeline behavior

- Blade tool: clicking a segment splits it at the click, and the tool then returns to Select. Holding Command during the click keeps the blade for another split. The pointer is a crosshair over the filmstrip while the blade is the tool. A "split at playhead" shortcut splits the segment under the playhead without changing the tool.
- The timeline shows **source time**, and the whole source always spans its width. Trimming does not rescale it.
- Each segment has a frame with a grabber at each end: gray, or yellow when the segment is selected. A cut keeps its thumbnails, dimmed and without color, and has no frame. A segment too narrow to hold its grabbers has them outside its edges, over the cut beside it, where there is room.
- Select tool: click a segment or one of its grabbers to select the segment; ⌫ deletes it, leaving a cut. Click a cut to select it; ⌫ or a double-click restores it, making the segments beside it one.
- Dragging a grabber into its own segment trims it and leaves a cut. Dragging it outward takes back a cut and stops at the next segment; if the two segments touched when the drag began, it moves the split between them instead. Every segment keeps at least one source frame.
- Double-clicking a grabber removes the split or the cut it borders.
- Holding the pointer still for half a second during a grabber drag, or the drag of an end of a bar on the caption or zoom track, magnifies the timeline and the tracks around that edge, to about 8 points for each source frame, until the pointer is released.
- The ends of a bar on the caption or zoom track are grabbed just inside it. A bar too narrow for that is grabbed just outside it, or by its outer thirds where another bar is close by.
- The playhead can be placed anywhere in the source, cuts included. Playback started in a cut begins at the next segment.
- Zoom track: a region is a bar on the zoom track labeled with its zoom percentage. Drag the bar to move it in time, drag its ends to change its range. The zoom tool (Z) is the switch between the two views of a zoom: with it the preview shows the whole crop, with the part the frame at the playhead will show lit and outlined, which follows the easing while frames are scrubbed or played, and the selected region's viewport as a rectangle with handles, locked to the output aspect ratio, dragged to move it and by a corner to resize it; with any other tool the preview shows the zoomed result. With the zoom tool the rectangle is always there to drag, as the crop tool's is: it is the selected region's viewport, or that of the region the playhead is in, or where the playhead is in no region the whole crop. Dragging a corner of the whole crop inward makes a region at the playhead with that viewport, as one undo step. A region dragged back out to the whole crop is no zoom and is removed. A double-click on the empty zoom track adds a region there. Regions never overlap, so a bar moves and stretches only as far as the bars beside it. A new region is two seconds long, and one added on the zoom track is at 200%. The hint line says when the selected region is enlarged past the source's pixels. The ease has no control in the app; a project file sets it.
- Crop tool: a crop rectangle with handles over the preview; Return applies, Escape cancels.

### Keyboard

Space play/pause · M sound off/on · ←/→ step one frame · J/K/L play backward, stop or play, play forward (press J or L again to go faster) · I/O set trim in/out · A select · B blade · C crop · T text · Z zoom · G GIF preview or source preview · ⌫ delete selected segment, caption or region · ⌘A select all captions · ⌘I settings panel · ⌘E export · ⌘C copy output · ⌘S save project · ⌘O open · ⌘0 full size or enlarged · ⌘B split at the playhead · Return and Escape apply and cancel a crop · ⌘Z/⇧⌘Z undo/redo.

### Finder integration

- Declare document types for `com.compuserve.gif`, `public.mpeg-4`, `com.apple.m4v-video`, `com.apple.quicktime-movie`, `public.mpeg`, `public.3gpp`, `public.3gpp2` and `public.dv-movie` with role Editor and **`LSHandlerRank` = `Alternate`**, so the app appears under "Open With" but never becomes the default. Verify after install that defaults did not change.
- Declare the project file as a type of the app's own, `com.naleid.muto.project`, with the extension `.muto`, conforming to `public.text`, with role Editor and `LSHandlerRank` = `Owner`, so that a project opens in Muto.
- Types left undeclared, which File > Open and a drop still try: MPEG transport streams (`.ts`, `.mts`), because those extensions are also TypeScript's, and AVI, because whether one opens depends on the codec inside it.

## 5. Preview and export model

The viewer shows the real output when asked to, so there is no separate export preview. The source preview and the export pull frames through the same path, so they cannot disagree. Which of the two is on show is the user's choice, made with the pill: the source preview plays more evenly than the output and has all its colors, so a switch made for the user would change how the picture looks and moves a few seconds after every edit.

1. **Source preview (instant).** Any edit is reflected immediately by showing source frames according to the current render plan, at reduced size: segments, speed, output frame rate, loop mode, crop, viewport and captions are all visible live. The pill reads "Source preview".
   Playback shows the plan's frames without the format's rounding of delays, in step with the screen's refresh: a source at 30 frames a second plays evenly, where the GIF made from it mixes delays of 3 and 4 centiseconds and plays with a slight judder. Only the GIF preview shows that.
2. **Background encode.** After settings have been stable for a short debounce, the app encodes the full output in the background with the current settings. Any edit cancels and restarts it.
3. **GIF preview.** When the encode finishes, the size readout shows the true size and the encoded bytes are kept in memory. If the GIF preview has been asked for, the viewer switches to the decoded frames of the encoded output, played with the output's own delays, and the pill reads "GIF preview". An edit puts the source preview back on show until the new output is encoded. The choice lasts until the pill is clicked again or another source is opened. The crop tool shows the whole source frame, which is always the source preview.
4. **Export…** The save panel opens at once. If the encoded output exists, those bytes are written when a destination is confirmed. If not, the output is encoded while the name is chosen, and after the panel closes a progress indicator beside the Export button shows how far the encode has got until the bytes are written, with a button that cancels the export; a canceled export writes nothing. The save panel suggests the source's folder and the name `<source name>-muto.<ext>`, with a number appended if that exists, as in `<source name>-muto 2.<ext>`. Never overwrite without the save panel's own confirmation.
5. **Copy** and **drag-out** use the same bytes and wait in the same way. Copy (Copy GIF in the Edit menu, ⌘C, or the button in the settings panel's footer) puts the GIF on the clipboard, as its bytes and as a file; while text is being typed, ⌘C copies the text. When the GIF is on the clipboard the pill reads "GIF copied to clipboard" until it fades. The thumbnail in the settings panel's footer is dragged out of the window, and the output is asked for when it is dropped.

The background encode and the estimate of section 6 start together. Whichever ends first is shown: an encode that ends first stops the estimate, and an estimate of more than 50 MB stops the encode. An output that is very likely over 50 MB is not encoded at all until its estimate says it is within that: the likely size is the size before the edit scaled by what the edit did, or for a source just opened the plan's frames and pixels at 0.05 bytes a pixel, which is the low end of what outputs come to. Above that size a full background encode is too slow and memory-hungry, so the estimate is kept and the output is encoded only when it is asked for: by a click on the pill for the GIF preview, which then shows how far the encode has got, or by Export. Encoding takes about a second for each 5 MB of output, whatever the output's length and size in pixels, so the estimate is the measure of how long the encode would take.

## 6. Size estimate

Encoded size is content-dependent and non-linear, and a few runs of frames taken at even spacing miss by 20% to 40% on clips whose bytes sit in a few frames. So the estimate measures the whole plan small and a few runs of it at the real settings:

- On each settings change (debounced), encode every forward frame of the plan at a quarter of each side as a **profile**, which shows where the bytes are. Cut the profile's cost into equal shares and encode a short **contiguous** run of frames at the real settings around the frame in the middle of each share. Each run gives what a frame costs at full size for each byte it costs in the profile; the profile's bytes scaled by that, plus the first frame measured on its own, is the estimate.
- A palindrome is measured on its forward frames; its backward frames show the same pictures and are counted at the same cost.
- A plan of few frames is encoded whole, and its estimate is exact.
- A plan of more than 1500 forward frames is profiled in 50 chunks of 30 consecutive frames at even spacing from its first frame to its last, and the frames between the chunks are not read, so the estimate of a long plan takes no longer than that of a plan of 1500 frames. The first frames of each chunk carry the cost of the jump from the chunk before, which no frame of the output costs, and are left out of the profile's cost.
- Present it as approximate ("≈ 2.0 MB"). Replace it with the exact size when the background encode completes.
- While an edit's size is being measured, show the size before the edit scaled by what the edit did to the number of frames and the pixels in each, as approximate and followed by an ellipsis ("≈ 3.0 MB…"): a clip made half as long again shows half as much again at once.
- Choosing the runs and the arithmetic are pure functions in Core with unit tests; the encodes run through the `Encoder` port.

## 7. CLI

Binary name `muto`. The CLI is a thin shell over Core and Adapters; it must not contain logic the GUI would need to duplicate. Mapping flags to a `Project` is a pure function in Core.

```
muto render <source> [-o <output>] [--project <file>] [options]
muto plan   <source> [--project <file>] [options] [--json]
muto open   <file or link>      # open a file, or a YouTube video from its link, in the app, which fetches the video
muto info   <source> [--json]
muto fetch  <link>              # fetch a YouTube video into the Muto folder in Movies and print its path
muto init   <source>            # print a project file with defaults for this source, naming it by its whole path
```

- The Homebrew cask links the command into Homebrew's own folder of commands. For an app installed without Homebrew, Muto > Install 'muto' Command links it into `~/.local/bin`, the XDG base directory specification's place for a user's own commands, and says so. The folder is made if it is missing; the shell's settings are never changed. A link to a copy of Muto is replaced, and anything else named `muto` there is left alone.
- `render` options mirror the project model: `--segment <start:end>` (repeatable), `--trim <start:end>`, `--speed`, `--fps`, `--loop none|forever|palindrome`, `--crop x,y,w,h`, `--width`, `--height`, `--scale`, `--quality`, `--caption <start:end:text>` (repeatable), `--subtitles <file>` (SRT, or json3 by its extension), `--caption-size`, `--caption-color`, `--caption-position x,y`, `--encoder muto|imageio`, `--overwrite`. `--trim` and `--segment` are not given together. Zoom regions have no flag; they come from a project file. `--estimate` prints an estimate of the output's size in bytes and writes no output.
- Precedence: built-in defaults < project file < command-line flags. A flag changes what it names and leaves the rest of the project file's edit. A width, height or scale flag replaces all three of the file's, since they are one choice, and caption or subtitle flags replace the file's captions.
- With `--project` and no `<source>`, use the `source` named in the project file, resolved relative to that file.
- Default output path: `<source name>-muto.<ext>` beside the source. Refuse to overwrite unless `--overwrite`.
- `plan` prints the render plan without decoding frames beyond what is needed for source facts. `--json` output is stable.
- Progress goes to stderr; machine-readable output goes to stdout. Non-zero exit codes for an invalid project (with field-level messages), an unreadable source, and encode failure.

## 8. Encoders

- The encoder is chosen through the `Encoder` port.
- GIF is written by Muto's own encoder, `MutoGIF`, chosen from a bake-off on the owner's files (`docs/bakeoff.md`, `docs/adr/0003-gif-encoder-written-here.md`). Apple's ImageIO encoder stays selectable with `--encoder imageio`.
- The build needs no third-party encoder.
- libwebp (BSD) is the route to animated WebP if that format is adopted.

## 9. Technical notes and pitfalls

- **GIF timing.** Delays are whole centiseconds. Browsers treat very small delays as 100 ms, so never emit a delay under 2 cs; the maximum real rate is 50 fps. Other formats have finer timing; see rule 9 of the format doc.
- **Uneven sampling.** An output rate that does not divide the source rate skips source frames unevenly and shows as judder. Rule 8 chooses a default that divides evenly.
- **Variable frame rate.** Video sources, screen recordings especially, may have uneven frame times. Never assume a constant rate; rule 6 samples by presentation time.
- **GIF sources have per-frame delays** that are often uneven. Preserve them.
- **Looping** in GIF is stored in the NETSCAPE2.0 extension; omit it for "none". Palindrome is not a format feature: the reversed frames are written into the file.
- **Memory.** Never hold full-resolution frames for the whole source. Stream frames from the source during encode; cache only downscaled frames for thumbnails and source preview playback.
- **Color.** Convert to sRGB before quantizing; tone-map HDR sources. Apply a video's preferred transform (rotation).
- **Film and camera footage is the hard case for GIF**: gradients and grain change every pixel on every frame. Judge encoders on it, not only on screen recordings.
- **Zoom and pan are expensive in GIF** for the same reason. The size estimate must sample inside zoom transitions so this cost is visible.
- **Zoom softness.** A viewport smaller than the output size is upscaled. Warn in the UI when a region would be upscaled beyond the source resolution.

## 10. Open questions for the owner

What this document asks for and is not built is listed under "Not built from the requirements" in `MILESTONES.md`.

- Check the name "Muto" against the App Store and the trademark register. No Homebrew cask or formula has it.
- The whole-number divisor ceiling for the default frame rate (milestone M2).
