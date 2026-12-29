#!/bin/sh
# Builds Fuel, installs it in Applications and launches it.
set -e
cd "$(dirname "$0")"

app=/Applications/Fuel.app
if [ -e "$app" ] && [ "$(defaults read "$app/Contents/Info" CFBundleIdentifier)" != io.github.ismail-elg.fuel ]; then
    echo "Another app named Fuel is already in Applications."
    exit 1
fi

./build.sh

pkill -x Fuel || true
rm -rf "$app"
cp -R .build/Fuel.app "$app"
open "$app"
