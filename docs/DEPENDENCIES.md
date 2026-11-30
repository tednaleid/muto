# Dependencies

Every third-party dependency, with its license and the reason it is here. Ask the owner before adding one.

| Dependency | License | Used by | Why |
|---|---|---|---|
| [swift-argument-parser](https://github.com/apple/swift-argument-parser) | Apache-2.0 | `muto` CLI | Parsing subcommands and the many `render` flags, with generated help. |

Each dependency's license text is in `Resources/Licenses`, one file named for the dependency, and the app bundle carries that folder in `Contents/Resources/Licenses`. A new dependency adds its license there.

## Decided against

| Candidate | License | Why not |
|---|---|---|
| A TOML library (TOMLKit, TOMLDecoder) | MIT | Core imports Foundation only, a project file uses a small part of TOML, and reading needs each problem's key path. Core has its own reader and writer. |
| gifski | AGPL-3.0, or commercial | Muto's own GIF encoder tied it in a blind comparison. See `docs/adr/0003-gif-encoder-written-here.md`. |

## Tools the build needs

Not linked into the product.

| Tool | Why |
|---|---|
| just | The only entry point for build, test, lint and run. |
| xcodegen | Generates the app's Xcode project from `project.yml`. |
| SwiftLint | Linting. |
| uv, with Pillow and click | Runs `scripts/generate-app-icon.py`, which `just icon` uses to make the app icon's sizes from one image. Needed only when the icon changes. |
