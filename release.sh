#!/bin/sh
# Makes the files for a release in .build/dist: the download, its notes and the update list.
# GitHub runs this for every version tag. It needs the private update key in SPARKLE_KEY.
set -e
cd "$(dirname "$0")"

./build.sh arm64 x86_64
version=$(defaults read "$PWD/.build/Fuel.app/Contents/Info" CFBundleShortVersionString)
repo=https://github.com/Ismail-Elg/claude-fuel
dist=.build/dist

rm -rf "$dist" .build/dmg
mkdir -p "$dist" .build/dmg
cp -R .build/Fuel.app .build/dmg/
ln -s /Applications .build/dmg/Applications
hdiutil create -quiet -volname Fuel -srcfolder .build/dmg -format UDZO "$dist/Fuel-$version.dmg"

# This version's part of the changelog.
awk -v heading="## $version" '/^## / { show = $0 == heading; next } show' CHANGELOG.md > "$dist/Fuel-$version.md"

echo "$SPARKLE_KEY" | .build/artifacts/sparkle/Sparkle/bin/generate_appcast --ed-key-file - \
    --embed-release-notes --download-url-prefix "$repo/releases/download/v$version/" --link "$repo" "$dist"
# With the wrong key it only prints a warning, and nobody could install the update.
grep -q edSignature "$dist/appcast.xml" || { echo "The update isn't signed. Check SPARKLE_KEY."; exit 1; }
