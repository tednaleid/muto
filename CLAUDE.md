# muto

Muto edits part of a video or an existing GIF into an animated image: a Swift library, a CLI (`muto`) and a macOS app sharing one core. For orientation (stack, commands, layout) see [ONBOARDING.md](./ONBOARDING.md). Use the terms in [GLOSSARY.md](./GLOSSARY.md) and no synonyms for them.

Read before working: `docs/REQUIREMENTS.md` (what it does), `docs/PROJECT_FORMAT.md` (project model and planner rules), `docs/architecture.md` (ports, test layers, dev server, licensing), `docs/MILESTONES.md` (order of work; do one step at a time).

## Rules

- Every command goes through `just`. `just check` must pass before work is called done. If a recipe is missing, add it.
- Build output goes to `/tmp/muto-build`, never into the repo: the repo is in Dropbox, which breaks codesign.
- `MutoCore` imports Foundation only. Ports are protocols in Core; adapters implement them; dependencies point inward.
- Planning and all rounding live in the planner. The preview, the CLI and export consume the same `RenderPlan`; playback's differs only in its delays, which the planner leaves unrounded for it (`TimingModel.playback`).
- Every change to a `Project` goes through `Editor`. Views and the dev server call `Editor`; they hold no edit logic.
- Tests use Swift Testing and are written first. The Core suite stays under 5 seconds.
- An adapter contract test asserts only what a fake cannot tell us. Never test planner or editor behaviour through an adapter, the CLI process or the GUI.
- Verify running-app behaviour with the `just inspect-*` recipes, not by reasoning about it.
- Ask Ted before adding a dependency and record it in `docs/DEPENDENCIES.md`. Never copy, port or closely translate GPL or AGPL source (gifski, libimagequant, gifsicle).
- A project stores source time only. Changing the project format needs Ted's approval and an update to `docs/PROJECT_FORMAT.md` in the same change.
- Never overwrite a file without an explicit instruction: `--overwrite`, a save panel's own confirmation, or Save Project on an edit that was opened from a project file or already saved to one, which writes to that file.
- If a decision contradicts a doc, stop and raise it.
