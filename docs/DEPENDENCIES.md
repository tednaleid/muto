# Dependencies

Every third-party dependency, with its licence and the reason it is here. Ask the owner before adding one.

| Dependency | Licence | Used by | Why |
|---|---|---|---|
| [swift-argument-parser](https://github.com/apple/swift-argument-parser) | Apache-2.0 | `muto` CLI | Parsing subcommands and the many `render` flags, with generated help. |

## Tools the build needs

Not linked into the product.

| Tool | Why |
|---|---|
| just | The only entry point for build, test, lint and run. |
| xcodegen | Generates the app's Xcode project from `project.yml`. |
| SwiftLint | Linting. |
