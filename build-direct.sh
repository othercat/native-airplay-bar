#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
cd "$(dirname "$0")"
mode="${1:---build}"
case "$mode" in --build|--test|--check-only) ;; *) echo "Usage: bash build-direct.sh [--build|--test|--check-only]" >&2; exit 2;; esac
mkdir -p build
stage="$(mktemp -d "$PWD/build/direct.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/NativePlayDirect.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
plutil -lint Direct/Info.plist
cp Direct/Info.plist "$app/Contents/"
cp LICENSE "$app/Contents/Resources/"
cp -R Licenses "$app/Contents/Resources/"
flags=(-framework AppKit -framework AVKit -framework AVFoundation -framework AudioToolbox -framework CoreAudio)
sign=(--options runtime --sign "${CODESIGN_IDENTITY:--}")
if [[ -n "${SPARKLE:-}" ]]; then
    flags+=(-F "$SPARKLE" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks)
    mkdir -p "$app/Contents/Frameworks"
    cp "$SPARKLE/LICENSE" "$app/Contents/Resources/Licenses/Sparkle.txt"
    ditto "$SPARKLE/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
    fw="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
    if [[ "${CODESIGN_IDENTITY:--}" == "-" ]]; then
        # An ad-hoc host has no Team ID for Hardened Runtime library validation.
        # Keep the vendor signatures on the pinned, verified Sparkle distribution.
        sign=(--sign -)
    else
        for component in "$fw"/XPCServices/*.xpc "$fw/Autoupdate" "$fw/Updater.app" "$app/Contents/Frameworks/Sparkle.framework"; do
            codesign --force "${sign[@]}" "$component"
        done
    fi
fi
bins=()
for arch in ${ARCHS:-$(uname -m)}; do
    case "$arch" in arm64|x86_64) ;; *) exit 2;; esac
    target="$arch-apple-macosx15.0"
    for file in Sources/Bridge Direct/Monitor; do
        xcrun --sdk macosx clang -std=c11 -O2 -target "$target" -Wall -Wextra -DNP_DIRECT -c "$file.c" -o "$stage/${file##*/}.o"
    done
    xcrun --sdk macosx swiftc -swift-version 5 -O -target "$target" \
        -import-objc-header Direct/Monitor.h Sources/{Applications,TapHelpers,ProcessTap,BarError}.swift Direct/*.swift "$stage/Bridge.o" "$stage/Monitor.o" \
        "${flags[@]}" -o "$stage/$arch"
    bins+=("$stage/$arch")
done
binary="$app/Contents/MacOS/NativePlayDirect"
xcrun lipo -create "${bins[@]}" -output "$binary"
codesign --force "${sign[@]}" "$app"
codesign --verify --strict --deep "$app"
if [[ "$mode" != --build ]]; then
    printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize"}' | "$binary" --mcp | grep -q '"airplaybar"'
    xcrun --sdk macosx clang -std=c11 -O2 -Wall -Wextra -Werror Tests/monitor.c Direct/Monitor.c -framework CoreAudio -o "$stage/check-monitor"
    "$stage/check-monitor"
    xcrun --sdk macosx swiftc -swift-version 5 -O Direct/{Stream,Presets,PermissionLights}.swift Tests/direct.swift -o "$stage/check-direct"
    "$stage/check-direct"
    if nm -u "$binary" | grep -E '(_socket|_listen|_NSAppleScript|_AESendMessage)$'; then
        echo "Unexpected relay or automation dependency" >&2
        exit 1
    fi
    if [[ "$mode" == --check-only ]]; then exit 0; fi
fi
if [[ -e build/NativePlayDirect.app ]]; then mv build/NativePlayDirect.app "$stage/previous.app"; fi
mv "$app" build/
echo "Built $PWD/build/NativePlayDirect.app"
