# ABOUTME: The entry point for every build, test, lint and run command in Muto.
# ABOUTME: All build output goes to /tmp/muto-build because the repo lives in Dropbox.

set dotenv-load := true

build_dir := "/tmp/muto-build"
spm       := "--scratch-path " + build_dir + "/spm"
app       := build_dir / "Debug/Muto.app"
contract_budget_seconds := "15"
contract_hang_seconds := "60"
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

# Write the app icon's sizes into App/Assets.xcassets from SOURCE, a square PNG of 1024 pixels a side or more, replacing the ones there
[group('setup')]
icon SOURCE:
    ./scripts/generate-app-icon.py '{{SOURCE}}'

# Show the commands that clear the macOS icon caches, for when Finder or the Dock still shows an old icon. Pass --force to run them, which asks for sudo and restarts the Dock and Finder.
[group('setup')]
nuke-icon-cache force="":
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Commands to clear macOS icon caches:"
    echo "  sudo rm -rf /Library/Caches/com.apple.iconservices.store"
    echo "  sudo find /private/var/folders/ -name com.apple.dock.iconcache or com.apple.iconservices -exec rm -rf"
    echo "  killall Dock Finder"
    echo
    if [ "{{force}}" = "--force" ]; then
        echo "Clearing caches (requires sudo)..."
        sudo rm -rf /Library/Caches/com.apple.iconservices.store
        sudo find /private/var/folders/ \( -name com.apple.dock.iconcache -or -name com.apple.iconservices \) -exec rm -rf {} \; 2>/dev/null || true
        killall Dock; killall Finder
        echo "Done. Dock and Finder restarted."
    else
        echo "Dry run. To execute, run:"
        echo "  just nuke-icon-cache --force"
    fi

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

# Build the muto CLI with optimization, for timing and for the bake-off
[group('build')]
build-cli-release:
    swift build {{spm}} -c release --product muto

# Build the debug app, with the CLI inside it
[group('build')]
build-app: generate build-cli
    {{xcb}} -quiet build

# Build the app as it is released, without the dev server, into /tmp/muto-build/Release
[group('build')]
build-app-release: generate build-cli-release
    {{replace(xcb, "-configuration Debug", "-configuration Release")}} -quiet build

# Remove build output and the generated Xcode project
[group('build')]
clean:
    rm -rf {{build_dir}} muto.xcodeproj .build

# Run the unit tests: Core, the GIF encoder, and dev server routing against a fake
[group('test')]
test:
    swift test {{spm}} --filter 'MutoCoreTests|MutoGIFTests|MutoDevHTTPTests'

# Run the adapter contract tests; fails if they take longer than the budget. A run that hangs is stopped, after showing what each of its threads was doing.
[group('test')]
test-contract:
    #!/usr/bin/env bash
    set -euo pipefail
    swift build {{spm}} --build-tests
    started=$(date +%s)
    # One at a time: on a busy machine AVFoundation sometimes says that a damaged file was read to its end.
    swift test {{spm}} --skip-build --no-parallel --filter MutoAdapterTests &
    tests=$!
    while kill -0 "$tests" 2>/dev/null; do
        if [ $(( $(date +%s) - started )) -ge {{contract_hang_seconds}} ]; then
            echo "The contract tests hang. Their threads:" >&2
            for process in $(pgrep -P "$tests"); do
                sample "$process" 1 -mayDie >&2 || true
                kill -9 "$process" || true
            done
            wait "$tests" || true
            exit 1
        fi
        sleep 0.2
    done
    wait "$tests"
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

# Set the version, write release notes, tag and push, which starts the release workflow. VERSION is bare, as in `just bump 0.2.0`; without it the last tag's patch number goes up by one.
[group('release')]
bump VERSION="":
    #!/usr/bin/env bash
    set -euo pipefail
    if [ -n "{{VERSION}}" ]; then
        version="{{VERSION}}"
    else
        prev=$(git describe --tags --abbrev=0 2>/dev/null || echo "0.0.0")
        IFS='.' read -r major minor patch <<< "$prev"
        version="${major}.${minor}.$((patch + 1))"
    fi

    if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "The version must be three numbers, as in 0.5.0, and '$version' is not." >&2
        exit 1
    fi

    echo "Bumping to version $version"

    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" Resources/Info.plist
    # The build number is the number of commits the release holds, so each release has a higher one than the last.
    /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(($(git rev-list --count HEAD) + 1))" Resources/Info.plist
    sed -i '' -E "s/version: \"[0-9.]+\"/version: \"$version\"/" Sources/muto/Muto.swift
    git add Resources/Info.plist Sources/muto/Muto.swift
    # The files may already hold this version, as they do before the first tag.
    git diff --cached --quiet || git commit -m "release Bump version to $version"

    prev_tag=$(git describe --tags --abbrev=0 2>/dev/null || echo "")
    if [ -n "$prev_tag" ]; then
        commit_log=$(git log "${prev_tag}..HEAD" --oneline --no-merges)
    else
        commit_log=$(git log --oneline --no-merges -20)
    fi

    notes_file=$(mktemp)
    trap 'rm -f "$notes_file"' EXIT

    if command -v claude &>/dev/null; then
        prompt="Generate concise release notes for version $version of Muto (a native macOS app and CLI that edits part of a video or GIF into an animated image).
    Here are the commits since ${prev_tag:-the beginning}:

    ${commit_log}

    Guidelines:
    - Group related commits into a single bullet point
    - Focus on user-facing changes, not implementation details
    - Skip version bumps, CI changes, and purely internal refactors
    - Keep each bullet to one line, use past tense
    - Output only a bullet list (- item), nothing else"

        echo "Generating release notes with Claude..."
        if claude -p "$prompt" > "$notes_file" 2>/dev/null; then
            echo "Release notes (generated by Claude):"
        else
            echo "$commit_log" | sed 's/^[0-9a-f]* /- /' > "$notes_file"
            echo "Release notes (from commit log, Claude failed):"
        fi
    else
        echo "$commit_log" | sed 's/^[0-9a-f]* /- /' > "$notes_file"
        echo "Release notes (from commit log):"
    fi
    cat "$notes_file"

    git tag -a "$version" -F "$notes_file"
    git push && git push --tags

# Install a released Muto into /Applications, replacing the copy there. VERSION is bare, as in `just install-release 0.2.0`; without it the latest release is installed. A running installed copy is quit first.
[group('release')]
install-release VERSION="":
    #!/usr/bin/env bash
    set -euo pipefail
    version="{{VERSION}}"
    if [ -z "$version" ]; then
        version=$(gh release view --json tagName --jq .tagName)
    fi
    target="/Applications/Muto.app"
    scratch=$(mktemp -d)
    mount="$scratch/mount"
    cleanup() {
        if [ -d "$mount/Muto.app" ]; then hdiutil detach "$mount" -quiet 2>/dev/null || true; fi
        rm -rf "$scratch"
    }
    trap cleanup EXIT

    echo "Downloading Muto $version..."
    gh release download "$version" --pattern 'Muto-*.dmg' --dir "$scratch"
    dmg=$(ls "$scratch"/Muto-*.dmg)

    # A release that Gatekeeper would refuse is not installed over one that works.
    if ! spctl -a -t open --context context:primary-signature "$dmg" 2>/dev/null; then
        echo "$(basename "$dmg") is not signed and notarized, so it was not installed." >&2
        exit 1
    fi

    mkdir "$mount"
    hdiutil attach "$dmg" -nobrowse -readonly -mountpoint "$mount" -quiet 2>/dev/null
    if [ ! -d "$mount/Muto.app" ]; then
        echo "$(basename "$dmg") holds no Muto.app." >&2
        exit 1
    fi

    if pkill -f "$target/Contents/MacOS/Muto"; then
        echo "Quit the installed Muto."
        while pgrep -f "$target/Contents/MacOS/Muto" >/dev/null; do sleep 0.2; done
    fi
    previous=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$target/Contents/Info.plist" 2>/dev/null || echo "none")
    rm -rf "$target"
    ditto "$mount/Muto.app" "$target"
    # macOS reads the file types of an app replaced in place some seconds later on its own; this makes it read them now.
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$target"
    installed=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$target/Contents/Info.plist")
    echo "Installed Muto $installed in /Applications (was $previous)."

# Create the Homebrew tap with a cask for the latest release, and say how to let the release workflow update it. Needed once.
[group('release')]
setup-homebrew-tap:
    ./scripts/setup-homebrew-tap.sh

# Delete a version's GitHub release and tag it again on the current commit, which runs the release workflow again. The tag keeps its notes. VERSION is bare, as in `just retag 0.2.0`.
[group('release')]
retag VERSION:
    #!/usr/bin/env bash
    set -euo pipefail
    notes=$(git tag -l --format='%(contents)' "{{VERSION}}" 2>/dev/null || echo "{{VERSION}}")
    notes_file=$(mktemp)
    trap 'rm -f "$notes_file"' EXIT
    echo "$notes" > "$notes_file"

    gh release delete "{{VERSION}}" --yes || true
    git push origin ":refs/tags/{{VERSION}}" || true
    git tag -d "{{VERSION}}" || true
    git tag -a "{{VERSION}}" -F "$notes_file"
    git push && git push --tags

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

# Fetch the YouTube video at LINK, a link or a video's id, and open it in the front window
[group('inspect')]
inspect-open-link LINK:
    @curl -s --max-time 600 -X POST {{dev}}/open -d '{{LINK}}' | jq .

# Perform an editor action: trim-start, trim-end, playhead, step, split, select, select-cut, join, delete, segment-start, segment-end, crop, width, height, scale, speed, fps, quality, loop-none, loop-forever, loop-palindrome, caption-add, select-caption, caption-select-all, caption-toggle, caption-move, caption-start, caption-end, caption-position, caption-size, caption-style-position, caption-style-size, zoom-add, select-zoom, zoom-move, zoom-start, zoom-end, zoom-scale, zoom-center, undo, redo. VALUE is seconds, frames for step, an index for select, select-cut and join, 'index seconds' for a segment edge, 'x y width height' in source pixels for crop (no value removes it), pixels for width and height, a multiple of the source size for scale, a multiple of the source's speed for speed, a rate for fps (no value for the default), 1 to 100 for quality, or for a caption its index followed by seconds, by x and y as fractions of the frame, or by a size as a fraction of its height (the caption-style actions take no index), or for a zoom region its index followed by seconds, by a scale, or by x and y as fractions of the crop.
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

# Choose the tool: select, blade, crop, text or zoom. Unlike a key, this works while the window is behind another app's.
[group('inspect')]
inspect-tool NAME:
    @curl -s --max-time 60 -X POST {{dev}}/tool -d '{{NAME}}' | jq .

# Save the current edit as a project file at PATH; pass OVERWRITE=1 to replace an existing file
[group('inspect')]
inspect-save-project PATH OVERWRITE="":
    @curl -s --max-time 60 -X POST '{{dev}}/save-project{{ if OVERWRITE != "" { "?overwrite=1" } else { "" } }}' -d '{{PATH}}' | jq .

# Export the current edit to PATH; pass OVERWRITE=1 to replace an existing file
[group('inspect')]
inspect-export PATH OVERWRITE="":
    @curl -s --max-time 300 -X POST '{{dev}}/export{{ if OVERWRITE != "" { "?overwrite=1" } else { "" } }}' -d '{{PATH}}' | jq .
