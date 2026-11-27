# Dependencies

Every third-party dependency, with its licence and the reason it is here. Ask the owner before adding one.

| Dependency | Licence | Used by | Why |
|---|---|---|---|
| [swift-argument-parser](https://github.com/apple/swift-argument-parser) | Apache-2.0 | `muto` CLI | Parsing subcommands and the many `render` flags, with generated help. |

## Decided against

| Candidate | Licence | Why not |
|---|---|---|
| gifski | AGPL-3.0, or commercial | Muto's own GIF encoder tied it in a blind comparison. See `docs/adr/0003-gif-encoder-written-here.md`. |

## Tools the build needs

Not linked into the product.

| Tool | Why |
|---|---|
| just | The only entry point for build, test, lint and run. |
| xcodegen | Generates the app's Xcode project from `project.yml`. |
| SwiftLint | Linting. |
| uv, with Pillow and click | Runs `scripts/generate-app-icon.py`, which `just icon` uses to make the app icon's sizes from one image. Needed only when the icon changes. |
