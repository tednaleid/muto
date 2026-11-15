#!/usr/bin/env bash
# ABOUTME: Fails if Sources/MutoCore imports anything other than Foundation.
# ABOUTME: SwiftPM cannot stop Core importing an Apple framework, so `just lint` runs this.

set -euo pipefail

core="Sources/MutoCore"

violations=$(grep -rEn '^[[:space:]]*(@[A-Za-z_]+[[:space:]]+)*import[[:space:]]' "$core" \
    | grep -Ev 'import[[:space:]]+Foundation[[:space:]]*$' || true)

if [ -n "$violations" ]; then
    echo "$core may import Foundation only. Found:"
    echo
    echo "$violations"
    echo
    echo "Move framework code to an adapter and reach it through a port."
    exit 1
fi

echo "$core imports: OK"
