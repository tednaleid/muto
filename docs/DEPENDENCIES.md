# Dependencies

Muto itself is under the MIT license, in `LICENSE`. This lists every third-party dependency, with its license and the reason it is here. Ask the owner before adding one.

| Dependency | License | Used by | Why |
|---|---|---|---|
| [swift-argument-parser](https://github.com/apple/swift-argument-parser) | Apache-2.0 | `muto` CLI | Parsing subcommands and the many `render` flags, with generated help. |
| [yt-dlp](https://github.com/yt-dlp/yt-dlp) | Unlicense | App and `muto` CLI, to fetch a YouTube video | YouTube has no way to fetch a video that it offers to other programs, and keeping up with its changes is this project's whole work. It is not built in or shipped: Muto downloads the project's own macOS build into `~/Library/Application Support/Muto` when a video is first fetched, checks it against the checksum published with the release, runs it as a separate program, and replaces the copy when it is a week old and there is a newer release. It is run without a JavaScript runtime, such as deno, by the owner's decision: a runtime adds weight, and it would run YouTube's code on the user's Mac. Without one, YouTube lists no captions for some videos. [Issue 4](https://github.com/tednaleid/muto/issues/4) has the measurements, and is where to start if yt-dlp comes to require one. |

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
