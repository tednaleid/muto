# Milestones

Do one milestone at a time, in order. A milestone is done when its "done when" holds and `just check` passes. Stop and check in with the owner at the end of each one, and wherever it says "owner decision".

Feature IDs (F1 …) refer to `REQUIREMENTS.md`. Rule numbers refer to "Semantics" in `PROJECT_FORMAT.md`.

## M1 · Skeleton

- `Package.swift` with `MutoCore`, the `muto` CLI and `MutoCoreTests`. `project.yml` for the app.
- `justfile` with the recipes listed in `ONBOARDING.md`. Build output in `/tmp/muto-build`.
- SwiftLint config, the Core import check, veer rules that send raw tool calls to `just`, CI running `just check`, the pre-commit hook.
- Core value types (`Time`, `TimeRange`, `PixelSize`, `PixelBuffer`) and the `Encoder` port.
- `docs/DEPENDENCIES.md`.

**Done when:** `just check` passes, the CLI prints help, the app opens an empty window, and the import check fails when a forbidden import is added to Core.

## M2 · Bake-off (owner decision)

Uses command-line tools on the owner's files in `samples/`. No Muto code is needed.

- GIF from: ImageIO, gifski, ffmpeg with palette generation, each with and without a gifsicle pass.
- The same clips as animated WebP (lossy and lossless), APNG and animated AVIF.
- A frame rate comparison on a 60 fps clip: 30, 25 and 20 fps.
- Record whether the samples have a constant or variable frame rate.
- A report: encode time, file size, and the output files for side-by-side viewing.

**Done when:** the report covers every sample. The owner chooses the divisor ceiling for rule 8, says which formats are worth supporting, and says whether ImageIO is good enough for the slice.

## M3 · Slice: open, trim, export

The thinnest path through every layer.

- Core: `Project` with segments, `SourceInfo`, the planner for time rules 1 to 6, 8, 9 and 11, `Editor` with trim, undo and redo.
- New package targets: `MutoAdapters` with its contract test target `MutoAdapterTests`, and `MutoDevHTTP`. `just test-contract` joins `just check` with a time budget.
- Adapters: AVFoundation `FrameRenderer`, ImageIO GIF `Encoder`.
- CLI: `muto info` and `muto render` with `--trim`, refusing to overwrite.
- App: one window with the preview, play and pause, a plain timeline bar with a playhead and two trim handles, and Export through a save panel (F1 by File > Open and drop on the window, F2, F3, F15 export only).
- Dev server with routes for state, project, plan, window screenshot, open a file, set the playhead, apply an editor action, and export to a path, each with a `just inspect-*` recipe.

**Done when:** the owner opens an MP4, trims it and exports a correct GIF from the app; the CLI produces the same plan for the same edit; an agent can do the same through `just inspect-*`.

## M4 · GIF encoder spike (time-boxed)

Done. The result is the `MutoGIF` target.

- A Foundation-only GIF encoder behind the `Encoder` port, written from the GIF89a specification and published algorithms.
- Judged in the M2 harness on film clips as well as screen recordings.

**Done when:** the time box ends, or the encoder is within 15% of gifski's file size with no difference visible to the owner on the samples.

## M5 · Encoder and licence decision (owner decision)

Decided: the M4 encoder is the default and gifski is not used. See `docs/adr/0003-gif-encoder-written-here.md`. At quality 90 the files total 7% more than gifski's and tied it by eye; a setting that matched gifski's size lost by eye and was withdrawn. At quality 100 they total 3% less (`docs/bakeoff.md`). Still open: a check by eye at quality 100, and the film, iphone and dark clips, which are 17% to 31% larger than gifski's at quality 90.

## M6 · Segments

- Split at the playhead, select, delete, trim either edge of any segment (F4).
- Filmstrip thumbnails drawn as segments, with a time ruler in source time.
- GIF source support: an ImageIO `FrameRenderer`, rule 7.

Built, and checked in the running app through `just inspect-*`. After the owner tried it, the timeline was changed to show the whole source at full width with framed segments and dimmed cuts (see "Timeline behaviour" in `REQUIREMENTS.md`). Not yet checked: the pointer (clicking a segment, the blade tool, dragging an edge) and the menu shortcuts, which only the owner can try. Left for later:

- Moving a grabber one frame at a time with the arrow keys.
- `--segment` on the CLI, with the other options in M7.
- Stepping moves by the source's average frame time, so on a GIF with uneven delays a step is not always one frame.
- A GIF source grows when it is encoded again: `samples/dune.gif` is 1.9 MB and comes out at 6.2 MB untouched at quality 90, because its frames are already dithered and the encoder dithers them again. Keeping a source frame's own colours when they fit one palette would avoid this.

## M7 · Frame and output settings

Built: crop, output size (width, height or scale), speed, frame rate, loop mode with the palindrome of rule 10, and quality, in the planner, on the CLI (`--crop`, `--width`, `--height`, `--scale`, `--speed`, `--fps`, `--loop`, `--quality`, and `--segment` for several kept parts) and in the app's settings panel. The panel is toggled by the sliders button or Command-I. A typed size is applied when its field gives up the keyboard, and the window resizes to show the output at full size. The preview shows the output's pixels, so a smaller output looks softer. The label beside Export gives the output's length, as does the panel beside the speed. The crop tool (C, or Crop beside Select and Blade) shows the whole frame with the crop rectangle over it: drag the inside to move it and an edge or corner to resize it, choose a shape to hold it to, and press Return to apply or Escape to cancel. Changing the crop keeps the output's pixels for each pixel of the source, so an output at half size stays at half size of the new crop. Checked in the running app with `just inspect-drag` and `just inspect-key`: dragging a corner and the inside, Return, Escape, undo and redo. Not checked there: the shape menu and Reset, whose rules have unit tests. Left for later: typing the crop's numbers, and moving it with the keyboard.

- Crop with an aspect-ratio lock (F8), output size (F10), speed (F5), frame rate (F6), loop mode (F7), quality (F11).
- Settings panel as a plain toggle. Space rules 12 to 14, time rules 4 and 10.
- CLI flags for the same settings.

## M8 · Captions

- Captions in the project model and the planner; text tool, on-preview editing, a time range on a track (F12).
- Owner decision on the caption fields before the format is extended. Decided: text, a range of source time, and a position, size and colour as fractions of the output frame; one caption style shared by every caption, which a caption overrides field by field; a fixed bold font with an outline, black or white by contrast with the letters; lines wrapped at 0.9 of the frame's width.
- Built so far: captions in the project, validation, the plan and the CLI (`--caption start:end:text`, with `--caption-size`, `--caption-color` and `--caption-position` for the caption style). A renderer draws them after the crop, through the `FrameRenderer` port, and the adapters draw with Core Text. Checked by eye on two exported samples.
- Built in the app: the Text tool (T). A click on the preview adds a caption at the playhead where the click was, with its text selected for typing; a drag moves a caption; a click on a caption, or a double click on it or on its bar, puts the keyboard in its text; a row under the preview, shown while a caption is selected, holds its text, size and colour (seven to choose from, or any from the system's colour panel); a caption track over the timeline has a bar for each caption, dragged to move it or by an end to change its range, and a double click on the empty track adds a caption there. A Command click on a bar selects it with the others, and a size or colour then changes for all of them. A size, colour or place set in the app is the caption's own; a new caption takes the size and colour of the caption selected last. Delete removes the selected captions. Everything typed while the text field has the keyboard is one undo step. Checked in the running app: adding, typing, moving on the preview and on the track, changing an end, deleting, undo and redo, playback, and an export with the caption in it.
- Left out by the owner's decision, to be taken up again only if wanted: typing straight onto the preview (the text is typed in the row under it), line breaks typed in the app, moving a caption with the keyboard, and a control in the app for the caption style, which the CLI and the project file set. Not checked in the running app: the size slider, the colour menu and the colour panel.
- Import from an SRT file: built in Core (`parseSRT`), as `muto render --subtitles FILE`, and in the app as File > Import Subtitles and as an offer made when a file with the source's name and the extension `.srt` lies beside the source. Every entry of the file becomes an ordinary caption with the caption style, whether or not its time is in a kept segment, and the captions are added after those already there as one undo step and selected. Tags are removed. An entry that runs into the next one ends where the next begins. An entry that cannot be read is left out and counted; one that starts after the source ends is left out. Command-A selects every caption. Subtitle tracks inside a video file, and other subtitle formats, are left out.

- Preview sound, built here at the owner's request and outside the original plan, which had audio as a non-goal: a `SoundPlayer` port, an AVFoundation adapter, the rule `soundCue` in Core that starts the sound at a frame's source time, lets it carry on while it is within 0.08 s of output time plus one source frame of the picture, and silences it while frames run backward, a speaker button with a volume slider, and M to turn it off and on. Checked in the running app by comparing the playhead with the player's time: in step across a cut, at twice the speed, after turning it off and on, and silent on the backward half of a palindrome. Not checked: the slider shown on hover, and how it sounds. The window's smallest width went from 640 to 720 points to hold the button.

## M9 · Size estimate and GIF preview

- Sampled size estimate with debounce (F13).
  - Built ahead of its turn, in Core and as `muto render --estimate`. The app shows it beside Export, 0.4 s after the project last changed, and keeps the previous figure followed by an ellipsis until the newer one arrives. The readout wraps to three lines at the window's smallest width.
  - The first method, three runs of five consecutive frames at even spacing, ran in about a second and was within 10% on ten of fifteen cases, but missed by 20% to 40% on five: one frame at a scene cut costs five times its neighbours, and a fresh run's first frames come out 10% to 30% cheaper than they do in the whole file.
  - The method built is the profile of section 6 of the requirements: five runs of two warm-up frames and three measured frames, a profile at a quarter of each side and no smaller than 240 pixels on its longer side. Measured on sixteen cases against real exports, fifteen are within 6% and the worst is 14.5% over, on `limn.mp4` at 828 wide, a mostly static screen recording of 1.2 MB. Placing the runs by the profile's cost, the floor on the profile's size and counting each run for the shares it stands for each removed a miss of 15% to 27%.
  - The estimate reads every frame once, so it is quicker than an export only when encoding is the larger part of the work: 5.9 s against 22 s for a 105 MB output and 3.2 s against 6.0 s for 26 MB, but 2.9 s against 1.5 s for a 3.7 MB screen recording and 3.6 s against 2.2 s for the 1.2 MB one. Where the export is the quicker of the two, the background full encode gives the exact size sooner than the estimate would.
  - Export read each frame by seeking; it now reads them in order. The in-order reader's larger files came from its scaler, not its colour: it decoded at full size and scaled with Core Graphics, which keeps more detail. It now scales while decoding, as the seeking renderer does, and on the SDR samples its pixels are the renderer's. Ten exports timed before and after: 4.9 s to 2.5 s, 5.1 s to 1.0 s, 5.1 s to 2.6 s, 7.1 s to 1.2 s, 4.4 s to 1.1 s, 6.2 s to 3.9 s, 3.9 s to 1.3 s, 2.8 s to 2.4 s for a palindrome, 11.2 s to 7.5 s, and a GIF source unchanged. Sizes are unchanged except for the HDR iPhone sample, 6.7% larger, and a size that does not keep the frame's shape exactly (414 by 315 from 1656 by 1258), 2.4% smaller.
  - The GIF encoder's output is not the same bytes on every run for some clips, though the size is. Not looked into.
  - The estimate's time grew with the plan's length, since the profile read every frame: 55 s for an 11 minute plan, and minutes for a 92 minute source just opened. A plan of more than 1500 forward frames is now profiled in 50 chunks of 30 frames. Measured against real exports of eight plans of 2250 to 16,700 frames, 45 MB to 627 MB: the whole profile was within 5.2% on seven and 17.3% under on one, in 8.5 s to 55 s; the chunked profile is within 5.6% on seven and 9.5% over on that one, in 6.6 s to 12.7 s. The whole 92 minute source at 1920 by 1080 is estimated in 17 s. Plans of 1500 frames or fewer are estimated as before. `limn.mp4` whole at 828 wide, 5.2 MB, is 34.7% over by either method.
  - While an edit's size is measured, the readout shows the size before the edit scaled by what the edit did to the frames and the pixels in each. An output that is very likely over 50 MB by that figure, or for a source just opened by its frames and pixels at 0.05 bytes a pixel, is not encoded in the background until its estimate says it is within the limit.
- Background full encode, cancelled by any edit; GIF preview playback; exact size; status pill (F14).
  - Built ahead of its turn: the encode, the exact size in the readout (shown without the ≈), and Export writing the encoded bytes when they are ready. The encode starts with the estimate and is stopped when the estimate comes to more than 50 MB. Across the sixteen cases an export took 1 s to 22 s and close to a second for each 5 MB, with one exception, a palindrome whose backward half is read slowly; pixels and frames did not predict the time, since two clips of the same size and near the same length took 1.4 s and 6.0 s. In the debug app the exact size arrived 1.9 s after an edit for the 3.7 MB screen recording and the 2.8 MB talking head, and for a 26.5 MB output the estimate arrived at 4.4 s and the exact size at 7.6 s; Export then wrote the file in 0.04 s. A 105 MB output kept its estimate, which arrived at 7.1 s with the encode running beside it until then.
  - Export waits for an encode that is still running and writes its bytes, with the encode's progress beside the button. An encode that is waited for runs to its end whatever the estimate comes to. Checked in the debug app on a 27 MB output whose encode takes 8.3 s: an export asked for 3 s after an edit ended 8.2 s after the edit; and on a 117 MB output, an export asked for 1 s after an edit ended 32.3 s after it, where the export's own encode takes 31.5 s. The save panel opens before the wait and the encode runs while the name is chosen, by the owner's decision.
  - The GIF preview and the pill. By the owner's decision the viewer does not switch to the encoded output by itself: a click on the pill asks for it, and another puts the source preview back. Asking for it above the limit encodes the output whatever its size, with the percentage in the pill, so the pill is the button for a GIF preview there. Checked in the debug app: the pill's click, the exact frame at the playhead against the source preview's, playback, an edit while it is on show (the source preview comes back, then the newer output), a 137 MB output asked for above the limit, and a palindrome. Playing the 30 frames a second sample on a 60 Hz screen, the source preview held 240 of 241 frames for two refreshes and the GIF preview held 174 for two, 33 for one and 33 for three; a simulation of the plan's delays of 3 and 4 centiseconds gives the same mix, and reading a frame of the encoded output takes about 2 ms. Not checked: how either looks on the glass, and sound during the GIF preview.
- Export reuses the encoded bytes (done); Copy and drag-out (F15), built:
  - Copy GIF (⌘C) puts the encoded bytes on the clipboard as a GIF, waiting for the encode as Export does. Checked in the debug app: after ⌘C the clipboard held a GIF of the output's 12,005,940 bytes, and ⌘C in a size field still copied the field's text. The Edit menu's Cut, Copy, Paste and Select All are the app's own items, because the system's Copy keeps ⌘C while it is disabled.
  - The settings panel has a footer with a thumbnail of the output and its size; the thumbnail is dragged out. Not checked: the drag itself, which the dev server's input cannot perform, and pasting the clipboard's GIF into other apps. The owner checked the drag, and found that Slack made a still picture of the pasted bytes, so Copy also puts a file of the output on the clipboard, kept in the system's temporary folder.
- Not built, by the owner's decision: a byte limit that searches scale, frame rate and quality to fit (was F16). The size readout says how large the output will be, and that is enough until the limit is asked for again.
- Measure encode times on the samples and set the threshold for on-demand GIF preview. Done: 50 MB estimated, about 10 s of encoding.

## M10 · Project file

- Owner decision: TOML or JSON. Decided: TOML, with a reader and writer of our own in Core, since no dependency was wanted for it. The file's name is the source's with the extension `.muto`.
- Built: reading and writing a project file in Core (`decodeProjectFile`, `encodeProjectFile`), with every problem reported at once by key path; `--project` on `muto render` and `muto plan`, with flags changing what they name; `muto plan`, with `--json` for the whole plan; `muto init`. Checked with the CLI on `meme1.mp4`: a project file and the same edit given as flags print the same plan as JSON, byte for byte.
- Built in the app: Save Project (⌘S), which writes to the file the edit was opened from or last saved to and otherwise asks through a save panel that offers `<source name>.muto` beside the source, and Save Project As (⇧⌘S), which always asks; opening a project file by File > Open, a drop, or the system (the app declares the type and owns it), which opens the source it names with its edit. A file with problems, or one that does not suit its source, leaves what is open as it was and shows every problem with its key path. Checked in the running app on `meme1.mp4`: an edit with two segments, a crop, a width, a speed, a caption and a palindrome loop, saved from the app, rendered with `muto render --project` to the same bytes as the app's export, and opened again in the app to the same project and plan. Not checked: the save panel itself, which the dev server cannot drive, and a double-click in Finder on an installed build.
- Save and open a project (F17); `--project` in the CLI; `muto init` and `muto plan`.

**Done when:** an edit saved from the app renders to an identical plan from the CLI.

## M11 · Zoom regions

- Space rules 15 to 21 in the planner.
- Built in Core and the CLI: zoom regions in the project and the project file, their validation, the viewport at a source time (`PlannedZoom`), and a renderer that reads every frame of a zoomed plan at one size and has the adapter resample each frame's viewport (`FrameRenderer.resampling`), so a reader of frames in order never starts again during a transition. A region whose viewport has fewer pixels than the output is a warning. Checked with the CLI on `meme1.mp4`: two adjacent regions ease in, pan from one to the other, and ease out.
- Built in the editor and the app: zoom region edits in `Editor` (add, select, move, either end, scale, centre, delete), the zoom tool, the zoom track with a bar for each region labelled with its percentage, the viewport rectangle on the preview, the zoomed result in the preview and in playback with any other tool, and the soft-frames warning in the hint line. Checked in the running app on `meme1.mp4`: adding by action, by a click on the preview and by a double-click on the track; dragging the rectangle, a corner and a bar; undo; playback through a region; and an edit with two regions saved and exported from the app, which `muto render --project` rendered to the same bytes and the app opened again. Not checked: the pointer's shapes over the rectangle, which a screenshot does not show.
- Zoom track, region bars, viewport rectangle on the preview locked to the output aspect ratio, whole-frame and zoomed toggle, upscaling warning (F9).

## Not built from the requirements

Found by a review of the documents against the code at 0.4.0. Each is asked for in `REQUIREMENTS.md` and is in no milestone above.

- The title bar's file name and source facts; the window's title is always "Muto".
- One window per source. There is one window, and opening a source replaces the edit without asking.
- J/K/L shuttle.
- The Format row of the settings panel, and the note that a palindrome roughly doubles size and duration.
- Advanced encoder options (F11): lossy level, dithering, colour count.
- A number appended to the suggested export name when that name exists.
- The warning above about 1600 px of width, and the stop above an estimated 1 GB (the app's confirmation and the CLI's `--force`).
- `--format` on the CLI, which has one format to offer.

## Found by the review and left as they are

- A new source opened while another is still opening can leave playback or the crop tool on the old one for a moment; the window between is short.
- The colour panel's pause timer can end the undo step of a drag begun within 600 ms of choosing a colour.
- The TOML reader accepts some text that is not TOML (`007`, `1.`, a table header after an inline table of the same name) and refuses a multi-line string that ends in a quotation mark. None of it is text Muto writes.
- Identical frames that add up to more than 655 seconds are shortened to that without a word.

## M13 · Polish: the window as a document

- Built: the file's name and icon in the title bar, the mark on the close button for changes kept nowhere, the question before opening over them, closing or quitting, Open Recent, notices in place of the red line (F18, F19), and a cancel button on an export under way with "Show in Finder" when it ends.
- Checked in the running app through the dev server: the title, the unsaved state across an edit, a save and an undo, and a warning notice from a project file with a reserved key.
- Checked through the dev server by clicking the buttons: a copy cancelled part way copies nothing and its encoding stops.
- Checked by the owner in the running app, since the dev server cannot drive them: the close button's mark, the questions about unsaved changes on opening, closing and quitting, Open Recent across a relaunch, an export cancelled from the Export button, and "Show in Finder".
- Built next: the menus regrouped as Playback, Clip and Tools, with the tools ticked and nothing live while no file is open; an empty window with the app's icon, an Open button and the five most recent files; a least window width of 840 points, so that the row of controls is not cut off at its ends.
- Looked at in the running app: the empty window without recent files. Not looked at: the menus, the recent files in the empty window, and the row of controls at the least width, which the dev server cannot show or set.

## M12 · Release

- `just bump` and `just retag`, signed and notarised DMG, Homebrew cask. Not before M5 is decided.
- Built ahead of its turn: `just bump` and `just retag`, the release workflow that signs, notarises and staples a DMG, the app icon, the document types that put Muto under Finder's Open With, and `just install-release`, which installs a release's app into /Applications.
- Not built, by the owner's decision while the repository is private: the Homebrew cask.

## Later ideas (not scheduled)

- Other output formats, if M2 supports them. Finder Quick Action. Sources that AVFoundation cannot open. Batch conversion from the CLI. Per-frame delay editing. Segment reordering.
- Opening a YouTube video from its URL. Needs research before it is scheduled: how the video would be fetched (YouTube offers no download API, so this most likely means running a tool such as yt-dlp, which would be a dependency or something the user installs), what YouTube's terms of service allow, whether only the wanted part can be fetched, and whether it rules out any way of distributing the app.
