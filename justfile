# ABOUTME: The entry point for every build, test, lint and run command in Muto.
# ABOUTME: All build output goes to /tmp/muto-build because the repo lives in Dropbox.

build_dir := "/tmp/muto-build"
spm       := "--scratch-path " + build_dir + "/spm"
app       := build_dir / "Debug/Muto.app"
contract_budget_seconds := "15"
xcb       := "xcodebuild -project muto.xcodeproj -scheme Muto -configuration Debug -destination 'platform=macOS,arch=arm64' SYMROOT=" + build_dir + ' CODE_SIGN_IDENTITY="-" CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=""'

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

# Build the debug app
[group('build')]
build-app: generate
    {{xcb}} -quiet build

# Remove build output and the generated Xcode project
[group('build')]
clean:
    rm -rf {{build_dir}} muto.xcodeproj .build

# Run the Core unit tests
[group('test')]
test:
    swift test {{spm}} --filter MutoCoreTests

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

# Launch the debug app in the foreground
[group('run')]
run: build-app
    open -W {{app}}

# Launch the debug app in the background
[group('run')]
run-bg: build-app
    @open {{app}}
    @echo "Muto running in the background. Use 'just stop' to quit."

# Quit the debug app. An installed copy of Muto is not touched.
[group('run')]
stop:
    @pkill -f '{{app}}/Contents/MacOS/Muto' || echo "Muto debug app not running"

# Render the sample clips with every available encoder; writes .llm/bakeoff/index.html
[group('bakeoff')]
bakeoff:
    ./scripts/bakeoff/bakeoff.py
