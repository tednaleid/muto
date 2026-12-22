# Muto

Muto turns part of a video, or an existing GIF, into an animated GIF on macOS. It is a native app, a command-line tool (`muto`) and a Swift library that share one core, so the app's preview, the CLI and the exported file all come from the same plan of frames.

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
