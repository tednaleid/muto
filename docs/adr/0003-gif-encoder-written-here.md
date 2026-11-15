# Muto's own GIF encoder is the default, and gifski is not used

GIF is written by `MutoGIF`, an encoder in this repo that imports Foundation only, written from the GIF89a specification and published algorithms: LZW from the specification, median cut (Heckbert, 1982) with k-means refinement (Lloyd, 1982) for the palette, Floyd and Steinberg (1976) error diffusion, and drawing only the pixels that changed. gifski is not linked, bundled or run.

gifski was the quality benchmark. In a blind comparison at quality 90 on seven clips, the owner preferred gifski on four and Muto's encoder on three, and was sure of none. Muto's files totalled 8% more. `docs/bakeoff.md` has the numbers.

## Considered options

- **Link gifski under AGPL.** Rejected: the whole app would have to be AGPL, which rules out a closed-source release and is generally held to conflict with App Store terms. It also adds a Rust toolchain to the build.
- **Buy gifski's commercial licence.** Rejected while quality is a tie: it buys an 8% size saving.
- **Run the user's installed `gifski` program.** Rejected: it does not work in a sandbox, needs a separate install, and its command line takes one frame rate, so it cannot follow the planner's per-frame delays.
- **Apple's ImageIO.** Rejected as the default: the owner ranked it last on every clip. It stays selectable.

## Consequences

- The choice between open source and the App Store is not constrained by the encoder.
- Encoder quality and file size are ours to improve, and ours to maintain.
- The rule against copying GPL or AGPL source matters more, not less: improvements must come from specifications and published papers.
- If Muto's encoder falls behind, gifski's commercial licence remains the fallback, and it would sit behind the same `Encoder` port.
