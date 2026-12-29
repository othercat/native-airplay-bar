#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Called locally with the tested executable, reference app and a fresh staging path.
set -euo pipefail
# The enclosing release directory is private. Sparkle expects 0755 and 0644 inside apps.
umask 022
cd "$(dirname "$0")/.."
[[ -z "${CI:-}" && -z "${GITHUB_ACTIONS:-}" && -z "${SPARKLE_PRIVATE_KEY:-}" ]]
binary="${1:?missing executable}"
reference="${2:?missing installed app}"
app="${3:?missing staging destination}"
sparkle="${SPARKLE:?set verified Sparkle directory}"
account=io.github.othercat.native-airplay-bar.direct.personal
[[ ! -e "$app" && -f "$binary" && ! -L "$binary" ]]
codesign --verify --deep --strict "$reference"
# The transport digest covers the bare executable. Verify the complete bundle after signing.
arches="$(xcrun lipo -archs "$binary")"
[[ " $arches " == *" arm64 "* && " $arches " == *" x86_64 "* ]]
name="$(codesign -dvv "$reference" 2>&1 | sed -n 's/^Authority=\(Apple Development: .*\)/\1/p')"
[[ -n "$name" ]]
identity="$(security find-identity -v -p codesigning | awk -F'"' -v name="$name" '$2==name{print $1}' | awk '{print $2}')"
[[ "$identity" =~ ^[0-9a-fA-F]{40}$ ]] || { echo "No unique matching Apple Development identity" >&2; exit 1; }
key="$("$sparkle/bin/generate_keys" --account "$account" -p)"
[[ ${#key} == 44 && "$key" != "$(plutil -extract SUPublicEDKey raw Direct/Info.plist)" ]]
info="$app/Contents/Info.plist"
mkdir -p "$app/Contents/"{Frameworks,Resources,MacOS}
cp "${4:-Direct/Info.plist}" "$info"
[[ "$(plutil -extract CFBundleIdentifier raw "$info")" == "$(plutil -extract CFBundleIdentifier raw "$reference/Contents/Info.plist")" ]]
plutil -replace SUPublicEDKey -string "$key" "$info"
plutil -replace SUFeedURL -string 'http://127.0.0.1:1/appcast.xml' "$info"
for flag in NPBPersonalUpdates SUVerifyUpdateBeforeExtraction SURequireSignedFeed SURequireFeedBundleIdentifier; do
    plutil -insert "$flag" -bool true "$info"
done
plutil -insert NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' "$info"
cp LICENSE "$app/Contents/Resources/"
cp -R Licenses "$app/Contents/Resources/"
cp "$sparkle/LICENSE" "$app/Contents/Resources/Licenses/Sparkle.txt"
cp "$binary" "$app/Contents/MacOS/NativePlayDirect"
chmod 755 "$app/Contents/MacOS/NativePlayDirect"
framework="$app/Contents/Frameworks/Sparkle.framework"
ditto "$sparkle/Sparkle.framework" "$framework"
fw="$framework/Versions/B"
for part in "$fw"/XPCServices/*.xpc "$fw/Autoupdate" "$fw/Updater.app" "$framework" "$app"; do
    codesign --force --options runtime --sign "$identity" "$part"
done
codesign --verify --strict --deep "$app"
requirement() { codesign -d -r- "$1" 2>&1 | sed -n 's/^.*designated => //p'; }
old_req="$(requirement "$reference")"
new_req="$(requirement "$app")"
[[ -n "$old_req" && -n "$new_req" ]]
codesign --verify --strict -R="$old_req" "$app"
codesign --verify --strict -R="$new_req" "$reference"
echo "Personal signature verified against installed identity in both directions."
