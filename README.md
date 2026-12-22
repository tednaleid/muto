# Muto

<p align="center">
  <img src="App/Assets.xcassets/AppIcon.appiconset/icon_512x512.png" width="256" alt="The Muto icon: a line drawing of a Mutoscope, with its viewing hood on top, its crank on the side and an M in the middle of its drum">
</p>

Muto is named for the [Mutoscope](https://en.wikipedia.org/wiki/Mutoscope), a coin-operated machine patented in 1895 that showed a short film to one person at a time. It worked like a flip book: turning a crank flipped through a reel of about 850 photographs on cards, which lasted about a minute. The icon is a drawing of one.

Muto turns part of a video, or an existing GIF, into an animated GIF on macOS. It is a native app, a command-line tool (`muto`) and a Swift library that share one core, so the app's preview, the CLI and the exported file all come from the same plan of frames.

![The Muto window with a music video open: the preview with the settings panel over it, and below it the caption track, the zoom track and the timeline with one segment selected](docs/images/muto-window.png)

## Examples

Part of [Salvatore Ganacci - Step-Grandma](https://www.youtube.com/watch?v=StYkb5kbM3o), only trimmed and made smaller:

![A woman looks from a man behind a chained door to a framed photo of him, then lets him in](https://github.com/user-attachments/assets/a2264d68-1d32-4a0f-90e1-81069ff3fc6d)

The same part with a crop, a zoom into the photo, and captions. This is the edit in the window above:

![The same scene cropped closer, with a zoom into the photo and the captions "Hacker Voice" and "I'M IN"](https://github.com/user-attachments/assets/3923cc31-1e7d-46be-9146-a13541e142f2)

Two segments of [Raiders of the Lost Ark - Warehouse](https://www.youtube.com/watch?v=TASlXWbMZyU), with captions:

![A crate captioned "ANXIETY" is nailed shut, then wheeled into a vast warehouse, captioned "DEALING WITH MY FEELINGS"](https://github.com/user-attachments/assets/77d997d0-7635-441a-bacd-d9a6d48babcc)

About a second of [The Astartes Project - Full 4K Remaster](https://www.youtube.com/watch?v=fUqNEd6rlNY), cropped and slowed to 0.75x:

![An armored figure in blue light with a bright flash at its chest](https://github.com/user-attachments/assets/f8c6a6b3-e96f-4c47-a326-f1b1ae7299e3)

The videos belong to their owners, and Muto's license does not cover the images made from them.

## What it does

- Open a video, a GIF, or a YouTube video from its link.
- Trim, split and cut segments on a timeline, and change speed, frame rate, size, loop mode and quality.
- Crop the frame, and zoom into part of it over a range of time.
- Add captions, or import them from an SRT file or from YouTube's json3 captions, which give one caption for each word. See [docs/word-captions.md](docs/word-captions.md).
- Show the encoded GIF and its true size before exporting, then export, copy or drag the GIF out.
- Save the edit as a `.muto` project file, which is text and holds times in the source only.

## Requirements

- macOS 26 or later, on Apple silicon.
- To build: Xcode with Swift 6, [just](https://github.com/casey/just), [xcodegen](https://github.com/yonaskolb/XcodeGen) and [SwiftLint](https://github.com/realm/SwiftLint).

## Install

With [Homebrew](https://brew.sh):

```
brew install --cask tednaleid/muto/muto
```

This installs the app and the `muto` command. To update:

```
brew update && brew upgrade --cask muto
```

Or download the signed, notarized DMG from [Releases](https://github.com/tednaleid/muto/releases) and drag Muto into Applications. Then choose Muto > Install 'muto' Command to link the command into `~/.local/bin`, which has to be on your `PATH`.

## Build and run from source

Every command goes through `just`. `just --list` shows them all.

```
just build            # the CLI and the app, into /tmp/muto-build
just run FILE         # launch the debug app, opening FILE if one is given
just cli ARGS         # build and run the muto CLI
just check            # tests, lint and build; the gate for CI and the pre-commit hook
just install-hooks    # install the pre-commit hook
```

Build output goes to `/tmp/muto-build`, never into the repository.

## The CLI

```
muto open   SOURCE                 # open a file, or a YouTube video from its link, in the app
muto info   SOURCE                 # duration, size and frame rate
muto render SOURCE -o OUT.gif      # render a source or a project file to a GIF
muto plan   SOURCE                 # print the frames an edit would give, without encoding
muto init   SOURCE                 # print a project file with the default settings
```

`render` takes the edit as flags, a project file, or both, with flags taking precedence. For example:

```
muto render talk.mp4 --trim 12:20 --width 480 --fps 15 --subtitles talk.en-orig.json3 -o talk.gif
```

`muto help render` lists every flag.

## Documentation

- [ONBOARDING.md](ONBOARDING.md): stack, commands, layout and architecture, for working on the code.
- [GLOSSARY.md](GLOSSARY.md): the vocabulary used in the code and the docs.
- [docs/REQUIREMENTS.md](docs/REQUIREMENTS.md): what the app and the CLI do.
- [docs/PROJECT_FORMAT.md](docs/PROJECT_FORMAT.md): the project file and the planner's rules.
- [docs/architecture.md](docs/architecture.md): ports and adapters, test layers and the dev server.
- [docs/DEPENDENCIES.md](docs/DEPENDENCIES.md): third-party dependencies and their licenses.

## License

Muto is under the [MIT license](LICENSE). The app includes [swift-argument-parser](https://github.com/apple/swift-argument-parser), which is under the Apache License 2.0; its license is in [Resources/Licenses](Resources/Licenses) and inside the app. To fetch a YouTube video, Muto downloads [yt-dlp](https://github.com/yt-dlp/yt-dlp) and runs it as a separate program; it is not part of Muto. See [docs/DEPENDENCIES.md](docs/DEPENDENCIES.md).
