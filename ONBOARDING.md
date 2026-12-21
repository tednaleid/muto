# Onboarding

## Stack

- Swift 6 language mode with strict concurrency. Minimum macOS 26.
- A SwiftPM package (`Package.swift`) holds the library targets and the CLI. An xcodegen `project.yml` generates the Xcode project for the app, which consumes the package locally. See `docs/adr/0001-swiftpm-package-with-xcodegen-app.md`.
- `just` is the only entry point. SwiftLint for linting. Swift Testing for tests.
- Bundle identifier `com.naleid.muto`; the debug app's is `com.naleid.muto.debug`, so its settings and recent files are its own.

## Common commands

| Command | Does |
|---|---|
| `just check` | Core tests, contract tests, lint and build. The CI gate and the pre-commit hook. |
| `just test` | Unit tests: Core, the GIF encoder, and dev server routing against a fake. Under 5 seconds. |
| `just test-contract` | Adapter contract tests, with a time budget. |
| `just test-only NAME` | The tests whose name contains NAME. |
| `just lint` | SwiftLint plus the Core import check. |
| `just build` | Build the CLI and the app into `/tmp/muto-build`. `just build-cli` and `just build-app` build one. |
| `just cli ARGS` | Build and run the `muto` CLI. |
| `just generate` | Regenerate the Xcode project from `project.yml`. |
| `just icon SOURCE` / `just nuke-icon-cache` | Write the app icon's sizes into `App/Assets.xcassets` from a 1024x1024 PNG; show, or with `--force` run, the commands that clear the macOS icon caches. |
| `just run [FILE]` / `just run-bg [FILE]` / `just stop` | Launch the debug app with `--dev`, in the foreground or background, opening FILE if one is given, and quit it. |
| `just bump [VERSION]` / `just retag VERSION` | Set the version, tag and push, which runs `.github/workflows/release.yml` to sign, notarize and attach a DMG to a GitHub release; or run that again for an existing version. `scripts/push-apple-secrets.sh` gives the repo the signing secrets, once. |
| `just install-release [VERSION]` | Download a release's DMG with `gh` and install its app into `/Applications`, replacing the copy there. The latest release unless a version is given. |
| `just inspect-*` | Read state from, and send actions to, the running debug app. `just --list` shows them all. |
| `just bakeoff` | Render the sample clips with every installed encoder. See `docs/bakeoff.md`. |
| `just bakeoff-only PREFIX` | Run again only the encoders whose name starts with PREFIX, such as `'gif muto'`, keeping the other results. |
| `just bakeoff-clip CLIP` | Run every encoder on one clip, such as `talk-30`, keeping the results for the other clips. |
| `just bakeoff-rank` | Rebuild the page for ranking the bake-off GIFs by eye and serve it on `localhost:8765` until stopped. |
| `just clean` | Remove build output and the generated Xcode project. Use this, never a bare `rm -rf`. |
| `just install-hooks` | Install the pre-commit hook. |

## Architecture

Hexagonal. `MutoCore` holds the project model, the planner, the editor and the port protocols, and imports Foundation only. Adapters implement the ports with Apple frameworks and encoder libraries. The CLI and the app are thin shells. `docs/architecture.md` has the full design, including the adapter and dev-server targets; `docs/MILESTONES.md` says which milestone adds each.

## Key paths

| Path | Holds |
|---|---|
| `Sources/MutoCore/` | Model, validation, planner, editor, ports |
| `Sources/MutoAdapters/` | AVFoundation and ImageIO frame renderers, caption drawing, the sound player, the ImageIO GIF encoder, `WholeFileEncoder` |
| `Sources/MutoGIF/` | Muto's own GIF encoder, Foundation only |
| `Sources/MutoDevHTTP/` | Debug-only HTTP server, its router and its surface port |
| `Sources/muto/` | CLI |
| `App/` | SwiftUI and AppKit app, composition root |
| `Resources/` | The app's Info.plist |
| `Tests/` | One directory per test target |
| `samples/` | Local sample media. Not tracked by git. |
| `.llm/inspect/`, `.llm/bakeoff/` | Screenshots and bake-off output. Not tracked by git. |

## Driving the running app

`just run-bg` starts the debug app with its dev server on `localhost:9876`; `just stop` quits it. Then, for example:

```
just inspect-open /tmp/clip.mp4
just inspect-action playhead 3
just inspect-action trim-start
just inspect-action trim-end 7
just inspect-action split 4
just inspect-action select 0
just inspect-action delete
just inspect-action segment-end '0 6.5'
just inspect-plan
just inspect-screenshot
just inspect-export /tmp/out.gif
```

The repo is inside Dropbox, and macOS asks for permission before an app reads files there. Until that prompt has been answered for the debug app, open a copy of a sample from outside Dropbox.

## Dig deeper

- `docs/REQUIREMENTS.md`: features, GUI and CLI behavior.
- `docs/PROJECT_FORMAT.md`: the project model and the numbered planner rules.
- `docs/architecture.md`: ports, test layers, dev server, sandbox readiness, licensing.
- `docs/MILESTONES.md`: order of work.
- `docs/word-captions.md`: YouTube's caption tracks, which one has a time for each word, and how to fetch it.
- `docs/adr/`: decisions that would otherwise look odd.
- `GLOSSARY.md`: the vocabulary.
