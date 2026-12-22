#!/usr/bin/env bash
# ABOUTME: Prints the Homebrew cask for a release of Muto, for the tap tednaleid/homebrew-muto.
# ABOUTME: Usage: write-cask.sh VERSION DMG, where DMG is the release's disk image.
set -euo pipefail

version="$1"
sha256=$(shasum -a 256 "$2" | awk '{print $1}')

cat << CASK
cask "muto" do
  version "${version}"
  sha256 "${sha256}"

  url "https://github.com/tednaleid/muto/releases/download/#{version}/Muto-#{version}.dmg"
  name "Muto"
  desc "Turn part of a video or an existing GIF into an animated GIF"
  homepage "https://github.com/tednaleid/muto"

  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "Muto.app"
  binary "#{appdir}/Muto.app/Contents/Helpers/muto"

  zap trash: [
    "~/Library/Application Support/Muto",
    "~/Library/Caches/com.naleid.muto",
    "~/Library/HTTPStorages/com.naleid.muto",
    "~/Library/Preferences/com.naleid.muto.plist",
  ]
end
CASK
