#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Run after build-direct.sh; optional second argument is the preceding release ZIP.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:?output directory required}"
previous="${2:-}"
app="${3:-$PWD/build/NativePlayDirect.app}"
info="$app/Contents/Info.plist"
if [[ -z "${3:-}" ]] && plutil -extract NPBPersonalUpdates raw "$info" >/dev/null 2>&1; then
    echo "A personal build cannot be packaged for public release." >&2
    exit 1
fi
version="$(plutil -extract CFBundleShortVersionString raw "$info")"
build="$(plutil -extract CFBundleVersion raw "$info")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$build" =~ ^[1-9][0-9]*$ ]]
[[ "${GITHUB_REF_NAME:-v$version}" == "v$version" ]]
[[ -d "$app/Contents/Frameworks/Sparkle.framework" ]]
codesign --verify --strict --deep "$app"
tools="${SPARKLE:?set SPARKLE to verified framework directory}/bin"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
stage="$(mktemp -d "$out/.pack.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
assets="$stage/assets"
mkdir "$assets"
archive="NativePlayDirect-$version.zip"
ditto -c -k --sequesterRsrc --keepParent "$app" "$assets/$archive"
if [[ -n "$previous" ]]; then
    ditto -x -k "$previous" "$stage/old"
    old="$stage/old/NativePlayDirect.app"
    codesign --verify --strict --deep "$old"
    oldBuild="$(plutil -extract CFBundleVersion raw "$old/Contents/Info.plist")"
    [[ "$oldBuild" =~ ^[1-9][0-9]*$ && "$oldBuild" -lt "$build" ]]
    [[ "$(plutil -extract CFBundleIdentifier raw "$old/Contents/Info.plist")" == "$(plutil -extract CFBundleIdentifier raw "$info")" ]]
    cp "$previous" "$assets/previous-$oldBuild.zip"
fi
prefix="https://github.com/othercat/native-airplay-bar/releases/download/v$version/"
args=(--download-url-prefix "$prefix" --versions "$build" --maximum-versions 1 --maximum-deltas 1 "$assets")
if [[ -n "${3:-}" ]]; then
    [[ -z "${CI:-}" && -z "${GITHUB_ACTIONS:-}" && -z "${SPARKLE_PRIVATE_KEY:-}" ]]
    [[ "$(plutil -extract NPBPersonalUpdates raw "$info")" == true ]]
    # Relative URLs let the signed feed use a new loopback port at each check.
    prefix=""
    args[1]="./"
    "$tools/generate_appcast" --account io.github.othercat.native-airplay-bar.direct.personal "${args[@]}"
elif [[ -n "${GITHUB_ACTIONS:-}" ]]; then
    : "${SPARKLE_PRIVATE_KEY:?missing signing key}"
    printf '%s' "$SPARKLE_PRIVATE_KEY" | env -u SPARKLE_PRIVATE_KEY "$tools/generate_appcast" --ed-key-file - "${args[@]}"
else
    "$tools/generate_appcast" --account io.github.othercat.native-airplay-bar.direct "${args[@]}"
fi
unset SPARKLE_PRIVATE_KEY
cp "$assets/$archive" "$assets/appcast.xml" "$out/"
files=("$archive" appcast.xml)
if [[ -n "$previous" ]]; then
    shopt -s nullglob
    deltas=("$assets"/*.delta)
    [[ "${#deltas[@]}" == 1 ]] || { echo "Expected one incremental patch"; exit 1; }
    "$tools/BinaryDelta" apply "$old" "$stage/rebuilt.app" "${deltas[0]}"
    codesign --verify --strict --deep "$stage/rebuilt.app"
    diff -qr --no-dereference "$app" "$stage/rebuilt.app"
    cp "${deltas[0]}" "$out/"
    files+=("$(basename "${deltas[0]}")")
fi
xcrun swift scripts/verify-feed.swift "$info" "$out" "$prefix" "${oldBuild:-}"
(cd "$out" && shasum -a 256 "${files[@]}" > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
