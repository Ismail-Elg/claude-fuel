#!/bin/sh
# Builds .build/Fuel.app for this Mac, or for the given chips: ./build.sh arm64 x86_64
set -e
cd "$(dirname "$0")"

app=.build/Fuel.app
# The newest version in the changelog.
version=$(sed -nE 's/^## ([0-9.]+)$/\1/p' CHANGELOG.md | head -1)
[ $# -gt 0 ] || set -- "$(uname -m)"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources"
for chip in "$@"; do
    # Without --disable-keychain, Swift looks for a GitHub password in the Keychain to download Sparkle.
    build="swift build -c release --disable-keychain --product Fuel --arch $chip"
    $build
    folder=$($build --show-bin-path)
    cp "$folder/Fuel" ".build/Fuel-$chip"
done
lipo -create .build/Fuel-* -output "$app/Contents/MacOS/Fuel"
rm .build/Fuel-*
cp -R "$folder/Sparkle.framework" "$app/Contents/Frameworks/"
cp Assets/Fuel.icns "$app/Contents/Resources/"
cp .build/artifacts/sparkle/Sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE"
cp Info.plist "$app/Contents/"
plutil -insert CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -insert CFBundleVersion -string "$version" "$app/Contents/Info.plist"
codesign --force --sign - "$app"
