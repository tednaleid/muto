# Onboarding

## Stack

- Swift 6 language mode with strict concurrency. Minimum macOS 26.
- A SwiftPM package (`Package.swift`) holds the library targets and the CLI. An xcodegen `project.yml` generates the Xcode project for the app, which consumes the package locally. See `docs/adr/0001-swiftpm-package-with-xcodegen-app.md`.
- `just` is the only entry point. SwiftLint for linting. Swift Testing for tests.
- Bundle identifier `com.naleid.muto`.

## Common commands

| Command | Does |
|---|---|
| `just check` | Core tests, contract tests, lint and build. The CI gate and the pre-commit hook. |
| `just test` | Core unit tests. Under 5 seconds. |
| `just test-contract` | Adapter contract tests, with a time budget. |
| `just test-only NAME` | The tests whose name contains NAME. |
| `just lint` | SwiftLint plus the Core import check. |
| `just build` | Build the CLI and the app into `/tmp/muto-build`. `just build-cli` and `just build-app` build one. |
| `just cli ARGS` | Build and run the `muto` CLI. |
| `just generate` | Regenerate the Xcode project from `project.yml`. |
| `just run` / `just run-bg` / `just stop` | Launch the debug app in the foreground or background, and quit it. |
| `just clean` | Remove build output. Use this, never a bare `rm -rf`. |
| `just install-hooks` | Install the pre-commit hook. |

## Architecture

Hexagonal. `MutoCore` holds the project model, the planner, the editor and the port protocols, and imports Foundation only. Adapters implement the ports with Apple frameworks and encoder libraries. The CLI and the app are thin shells. `docs/architecture.md` has the full design, including the adapter and dev-server targets; `docs/MILESTONES.md` says which milestone adds each.

## Key paths

| Path | Holds |
|---|---|
| `Sources/MutoCore/` | Model, validation, planner, editor, ports |
| `Sources/MutoAdapters/` | AVFoundation frame renderer, ImageIO GIF encoder |
| `Sources/muto/` | CLI |
| `App/` | SwiftUI and AppKit app, composition root |
| `Resources/` | The app's Info.plist |
| `Tests/` | One directory per test target |
| `samples/` | Local sample media. Not tracked by git. |

## Dig deeper

- `docs/REQUIREMENTS.md`: features, GUI and CLI behaviour.
- `docs/PROJECT_FORMAT.md`: the project model and the numbered planner rules.
- `docs/architecture.md`: ports, test layers, dev server, sandbox readiness, licensing.
- `docs/MILESTONES.md`: order of work.
- `docs/adr/`: decisions that would otherwise look odd.
- `GLOSSARY.md`: the vocabulary.
