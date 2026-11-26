# ABOUTME: The entry point for every build, test, lint and run command in Muto.
# ABOUTME: All build output goes to /tmp/muto-build because the repo lives in Dropbox.

set dotenv-load := true

build_dir := "/tmp/muto-build"
spm       := "--scratch-path " + build_dir + "/spm"
app       := build_dir / "Debug/Muto.app"
contract_budget_seconds := "15"
dev       := "localhost:9876"
rank_port := "8765"
sign_identity := env_var_or_default("MUTO_CODE_SIGN_IDENTITY", "-")
xcb       := "xcodebuild -project muto.xcodeproj -scheme Muto -configuration Debug -destination 'platform=macOS,arch=arm64' SYMROOT=" + build_dir + ' CODE_SIGN_IDENTITY="' + sign_identity + '" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM="" SWIFT_OPTIMIZATION_LEVEL=-O'

default:
    @just --list

# Regenerate muto.xcodeproj from project.yml
[group('setup')]
generate:
    xcodegen generate --quiet

# Install the pre-commit hook that runs `just check`
[group('setup')]
install-hooks:
    #!/usr/bin/env bash
    set -euo pipefail
    printf '#!/bin/sh\njust check\n' > .git/hooks/pre-commit
    chmod +x .git/hooks/pre-commit
    echo "Installed pre-commit hook: .git/hooks/pre-commit"

# Build the CLI and the app
[group('build')]
build: build-cli build-app

# Build the muto CLI
[group('build')]
build-cli:
    swift build {{spm}} --product muto

# Build the muto CLI with optimisation, for timing and for the bake-off
[group('build')]
build-cli-release:
    swift build {{spm}} -c release --product muto

# Build the debug app
[group('build')]
build-app: generate
    {{xcb}} -quiet build

# Remove build output and the generated Xcode project
[group('build')]
clean:
    rm -rf {{build_dir}} muto.xcodeproj .build

# Run the unit tests: Core, the GIF encoder, and dev server routing against a fake
[group('test')]
test:
    swift test {{spm}} --filter 'MutoCoreTests|MutoGIFTests|MutoDevHTTPTests'

# Run the adapter contract tests; fails if they take longer than the budget
[group('test')]
test-contract:
    #!/usr/bin/env bash
    set -euo pipefail
    swift build {{spm}} --build-tests
    started=$(date +%s)
    swift test {{spm}} --skip-build --filter MutoAdapterTests
    elapsed=$(( $(date +%s) - started ))
    if [ "$elapsed" -gt {{contract_budget_seconds}} ]; then
        echo "Contract tests took ${elapsed}s; the budget is {{contract_budget_seconds}}s. Remove or speed up tests." >&2
        exit 1
    fi

# Run the tests whose name contains NAME
[group('test')]
test-only NAME:
    swift test {{spm}} --filter '{{NAME}}'

# SwiftLint plus the Core import check
[group('check')]
lint:
    swiftlint lint --strict --quiet
    ./scripts/check-core-imports.sh

# The CI gate and the pre-commit hook
[group('check')]
check: test test-contract lint build

# Run the muto CLI with ARGS
[group('run')]
cli *ARGS: build-cli
    @{{build_dir}}/spm/debug/muto {{ARGS}}

# Launch the debug app in the foreground, with the dev server on localhost:9876, and open FILE in it if one is given
[group('run')]
run FILE="": build-app
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n '{{FILE}}' ]; then just _open-when-ready '{{FILE}}' & fi
    open -W {{app}} --args --dev

# Launch the debug app in the background, with the dev server on localhost:9876, and open FILE in it if one is given. An app that is already running is left as it is; `just stop` first to run a newer build.
[group('run')]
run-bg FILE="": build-app
    @open -g {{app}} --args --dev
    @if [ -n '{{FILE}}' ]; then just _open-when-ready '{{FILE}}'; fi
    @echo "Muto running in the background. Use 'just stop' to quit."

# Open FILE in the debug app once its dev server answers, which is a moment after launch
_open-when-ready FILE:
    #!/usr/bin/env bash
    set -euo pipefail
    for _ in $(seq 1 50); do
        if curl -sf --max-time 1 {{dev}}/state > /dev/null; then
            curl -sf --max-time 300 -X POST {{dev}}/open -d "$(realpath '{{FILE}}')" > /dev/null
            exit 0
        fi
        sleep 0.2
    done
    echo "Muto's dev server did not answer, so '{{FILE}}' was not opened" >&2
    exit 1

# Quit the debug app. An installed copy of Muto is not touched.
[group('run')]
stop:
    @pkill -f '{{app}}/Contents/MacOS/Muto' || echo "Muto debug app not running"

# Render the sample clips with every available encoder; writes .llm/bakeoff/index.html
[group('bakeoff')]
bakeoff: build-cli-release
    ./scripts/bakeoff/bakeoff.py

# Run again only the encoders whose name starts with PREFIX, for example 'gif muto', keeping the other results
[group('bakeoff')]
bakeoff-only PREFIX: build-cli-release
    ./scripts/bakeoff/bakeoff.py --only '{{PREFIX}}'

# Run every encoder on one clip, for example talk-30, keeping the results for the other clips
[group('bakeoff')]
bakeoff-clip CLIP: build-cli-release
    ./scripts/bakeoff/bakeoff.py --only '' '{{CLIP}}'

# Rebuild the GIF ranking page from the last bake-off without encoding again, and serve it locally so its GIFs can be paused and stepped
[group('bakeoff')]
bakeoff-rank:
    #!/usr/bin/env bash
    set -euo pipefail
    ./scripts/bakeoff/bakeoff.py --rank-only > /dev/null
    echo "Serving the ranking page at http://127.0.0.1:{{rank_port}}/rank.html. Press Ctrl-C to stop."
    (sleep 1 && open "http://127.0.0.1:{{rank_port}}/rank.html") &
    exec python3 -m http.server {{rank_port}} --bind 127.0.0.1 --directory .llm/bakeoff

# Source, playhead, segments, undo state and the last error of the running app
[group('inspect')]
inspect-state:
    @curl -sf --max-time 60 {{dev}}/state | jq .

# The project being edited
[group('inspect')]
inspect-project:
    @curl -sf --max-time 60 {{dev}}/project | jq .

# A summary of the render plan; pass FRAMES=1 to list every frame
[group('inspect')]
inspect-plan FRAMES="":
    @curl -sf --max-time 60 '{{dev}}/plan{{ if FRAMES != "" { "?frames=1" } else { "" } }}' | jq .

# Save a PNG of the window under .llm/inspect/ and print its path
[group('inspect')]
inspect-screenshot path=(".llm/inspect/screenshot-" + `date +%Y%m%d-%H%M%S` + ".png"):
    @mkdir -p .llm/inspect && curl -sf {{dev}}/screenshot -o '{{path}}' && echo '{{path}}'

# Open the video at FILE
[group('inspect')]
inspect-open FILE:
    @curl -s --max-time 300 -X POST {{dev}}/open -d "$(realpath '{{FILE}}')" | jq .

# Perform an editor action: trim-start, trim-end, playhead, step, split, select, select-cut, join, delete, segment-start, segment-end, crop, width, height, scale, speed, fps, quality, loop-none, loop-forever, loop-palindrome, undo, redo. VALUE is seconds, frames for step, an index for select, select-cut and join, 'index seconds' for a segment edge, 'x y width height' in source pixels for crop (no value removes it), pixels for width and height, a multiple of the source size for scale, a multiple of the source's speed for speed, a rate for fps (no value for the default), or 1 to 100 for quality.
[group('inspect')]
inspect-action NAME VALUE="":
    @curl -s --max-time 300 -X POST {{dev}}/action -d '{{NAME}} {{VALUE}}' | jq .

# Bring the app in front of every other app's windows. Key, type, click and drag need it there; it takes the keyboard from whatever was in front.
[group('inspect')]
inspect-front:
    @open {{app}}

# Press a key in the window: a name (return, tab, space, delete, escape, left, right, up, down) or a character, after any modifiers, as in cmd+shift+z
[group('inspect')]
inspect-key KEY:
    @curl -s --max-time 60 -X POST {{dev}}/key -d '{{KEY}}' | jq .

# Type TEXT into the window, one key for each character
[group('inspect')]
inspect-type TEXT:
    @curl -s --max-time 60 -X POST {{dev}}/type -d '{{TEXT}}' | jq .

# Click in the window at X Y, in points from the top left of its content (half a screenshot's pixels on a Retina display). COUNT=2 is a double-click; MODIFIERS as in cmd+shift.
[group('inspect')]
inspect-click X Y COUNT="1" MODIFIERS="":
    @curl -s --max-time 60 -X POST {{dev}}/click -d '{{X}} {{Y}} {{COUNT}} {{MODIFIERS}}' | jq .

# Drag in the window from X1 Y1 to X2 Y2, holding the pointer down for HOLD seconds before release
[group('inspect')]
inspect-drag X1 Y1 X2 Y2 HOLD="0" MODIFIERS="":
    @curl -s --max-time 60 -X POST {{dev}}/drag -d '{{X1}} {{Y1}} {{X2}} {{Y2}} {{HOLD}} {{MODIFIERS}}' | jq .

# Start playback
[group('inspect')]
inspect-play:
    @curl -s --max-time 300 -X POST {{dev}}/play | jq .

# Pause playback
[group('inspect')]
inspect-pause:
    @curl -s --max-time 300 -X POST {{dev}}/pause | jq .

# Export the current edit to PATH; pass OVERWRITE=1 to replace an existing file
[group('inspect')]
inspect-export PATH OVERWRITE="":
    @curl -s --max-time 300 -X POST '{{dev}}/export{{ if OVERWRITE != "" { "?overwrite=1" } else { "" } }}' -d '{{PATH}}' | jq .
