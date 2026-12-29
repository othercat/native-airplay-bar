#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
repo=othercat/native-airplay-bar
target="${1:?output directory required}"
mkdir -p "$target"
gh api "repos/$repo/releases?per_page=100" > "$target/releases.json"
prev=$(jq -r '[.[] | select(.draft == false) | select(.tag_name | test("^v[0-9]+[.][0-9]+[.][0-9]+$")) | select(any(.assets[]; .name == "appcast.xml"))] | sort_by(.tag_name[1:] | split(".") | map(tonumber)) | last | .tag_name // empty' "$target/releases.json")
if [[ -z "$prev" ]]; then
    [[ "$GITHUB_REF_NAME" == v0.2.0 ]] || { echo "Previous release unavailable"; exit 1; }
    exit 0
fi
name="NativePlayDirect-${prev#v}.zip"
gh release download "$prev" -R "$repo" -p "$name" -p appcast.xml -p SHA256SUMS -D "$target"
cd "$target"
grep -F "  $name" SHA256SUMS | shasum -a 256 -c -
mv "$name" previous.zip
