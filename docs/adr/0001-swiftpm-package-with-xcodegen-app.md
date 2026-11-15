# SwiftPM package for the library and CLI, xcodegen for the app

Muto's library targets and CLI are a SwiftPM package, and only the app is an xcodegen project that consumes that package locally. The owner's other Mac apps (fiti, montty) use xcodegen alone, and fiti recorded that choice as giving up fast `swift test`. Muto differs because it ships a real library and a CLI: the package lets the compiler enforce that Core depends on nothing, and it runs the Foundation-only Core suite in about a second without xcodebuild.

## Considered options

- **xcodegen only**, as in fiti. The unit test target's source list would be the boundary. Rejected: slower test loop, and the CLI would be a second Xcode target with no benefit.
- **SwiftPM only.** Rejected: an app bundle with an Info.plist, document types, entitlements, an icon and signing is awkward to produce from a package alone.

## Consequences

- There are two build systems. `just` hides the difference; nobody runs `swift` or `xcodebuild` directly.
- SwiftPM's scratch directory and Xcode's build products both go to `/tmp/muto-build`, because the repo is in Dropbox.
- The package cannot stop Core importing an Apple framework, so `just lint` runs an import check.
