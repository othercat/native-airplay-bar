#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")"
if [ "$(uname -s)" != Darwin ]; then
    echo "Requires macOS 15+ and the Xcode Command Line Tools." >&2
    exit 1
fi
mode="${1:---build}"
case "$mode" in --build|--test|--run) ;; *) echo "Usage: ./build.sh [--build|--test|--run]" >&2; exit 2;; esac
target="$(uname -m)-apple-macosx15.0"
mkdir -p build
stage="$(mktemp -d "$PWD/build/tmp.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/NativePlayBar.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
cp -R Licenses "$app/Contents/Resources/"
xcrun --sdk macosx clang -std=c11 -O2 -target "$target" -Wall -Wextra -c Sources/Bridge.c -o "$stage/Bridge.o"
xcrun --sdk macosx swiftc -swift-version 5 -O -target "$target" \
    -import-objc-header Sources/Bridge.h Sources/*.swift "$stage/Bridge.o" \
    -framework AppKit -framework AVFoundation -framework AudioToolbox -framework CoreAudio \
    -o "$app/Contents/MacOS/NativePlayBar"
plutil -lint NativePlayBar.entitlements
codesign --force --options runtime --entitlements NativePlayBar.entitlements --sign "${CODESIGN_IDENTITY:--}" "$app"
codesign --verify --strict "$app"
if [[ "$mode" == --test ]]; then
    "$app/Contents/MacOS/NativePlayBar" --self-test
fi
if [[ -e build/NativePlayBar.app ]]; then mv build/NativePlayBar.app "$stage/previous.app"; fi
mv "$app" build/
echo "Built $PWD/build/NativePlayBar.app"
if [[ "$mode" == --run ]]; then open "$PWD/build/NativePlayBar.app"; fi
