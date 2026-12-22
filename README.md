# Muto

Muto turns part of a video, or an existing GIF, into an animated GIF on macOS. It is a native app, a command-line tool (`muto`) and a Swift library that share one core, so the app's preview, the CLI and the exported file all come from the same plan of frames.

The repository is private and the app is at an early version. There is no license yet; all rights are reserved.

## What it does

- Trim, split and cut segments on a timeline, and change speed, frame rate, size, loop mode and quality.
- Crop the frame, and zoom into part of it over a range of time.
- Add captions, or import them from an SRT file or from YouTube's json3 captions, which give one caption for each word. See [docs/word-captions.md](docs/word-captions.md).
- Show the encoded GIF and its true size before exporting, then export, copy or drag the GIF out.
- Save the edit as a `.muto` project file, which is text and holds times in the source only.

## Requirements

- macOS 26 or later.
- To build: Xcode with Swift 6, [just](https://github.com/casey/just), [xcodegen](https://github.com/yonaskolb/XcodeGen) and [SwiftLint](https://github.com/realm/SwiftLint).

## Install a release

Releases are signed, notarized DMGs attached to GitHub releases. With the [GitHub CLI](https://cli.github.com) signed in to an account that can read this repository:

```
just install-release
```

This installs the latest release's app into `/Applications`. Give a version, as in `just install-release 0.4.0`, for a particular one.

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

The app holds the command: choose Muto > Install 'muto' Command to link it into `~/.local/bin`, which has to be on your `PATH`. From source, use `just cli` instead.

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
