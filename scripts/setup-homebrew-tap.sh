#!/usr/bin/env bash
# ABOUTME: Creates the tednaleid/homebrew-muto tap on GitHub, with a cask for the latest release, and says how to give the
# ABOUTME: release workflow access to it. Run once; the release workflow updates the cask from then on.
set -euo pipefail

owner="tednaleid"
tap="homebrew-muto"
scripts=$(cd "$(dirname "$0")" && pwd)

if ! gh auth status &>/dev/null; then
    echo "Sign in to the GitHub CLI first: gh auth login" >&2
    exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

version=$(gh release view --repo "$owner/muto" --json tagName --jq .tagName)
echo "Downloading Muto $version..."
gh release download "$version" --repo "$owner/muto" --pattern 'Muto-*.dmg' --dir "$work"

if gh repo view "$owner/$tap" &>/dev/null; then
    echo "$owner/$tap is there already."
else
    gh repo create "$owner/$tap" --public --description "Homebrew tap for Muto, which turns part of a video or GIF into an animated GIF"
fi
gh repo clone "$owner/$tap" "$work/tap"
cd "$work/tap"

mkdir -p Casks
"$scripts/write-cask.sh" "$version" "$work/Muto-$version.dmg" > Casks/muto.rb
cat > README.md << 'README'
# homebrew-muto

Homebrew tap for [Muto](https://github.com/tednaleid/muto), which turns part of a video, or an existing GIF, into an animated GIF.

## Install

```bash
brew install --cask tednaleid/muto/muto
```

This installs the app and the `muto` command.

## Update

```bash
brew update && brew upgrade --cask muto
```
README

git add Casks/muto.rb README.md
if git diff --cached --quiet; then
    echo "The tap is up to date."
else
    git commit -m "Cask for Muto $version"
    git push -u origin HEAD
fi

cat << NEXT

The tap: https://github.com/$owner/$tap

The release workflow needs a token to update the cask:

1. Go to https://github.com/settings/personal-access-tokens/new
2. Token name: muto-homebrew-tap
3. Repository access: Only select repositories, $owner/$tap
4. Permissions: Contents, Read and write
5. Generate the token, copy it, and paste it when this asks for it:

   gh secret set HOMEBREW_TAP_TOKEN --repo $owner/muto
NEXT
