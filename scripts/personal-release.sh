#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# On the signing Mac run this once after pushing the reviewed release commit.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=othercat/native-airplay-bar
branch=task/task-01-native-playback
sha="$(git rev-parse HEAD)"
[[ -z "${CI:-}" && -z "${GITHUB_ACTIONS:-}" && -z "${SPARKLE_PRIVATE_KEY:-}" ]]
[[ "$(git branch --show-current)" == "$branch" && -z "$(git status --porcelain)" ]] || {
    echo "Run from the clean reviewed task branch." >&2; exit 1
}
live="$HOME/Applications/NativePlayDirect.app"
root="$HOME/Workspace/ProcessingRoot/native-airplay-bar/PersonalUpdates"
installed="$live/Contents/Info.plist"
[[ "$(plutil -extract NPBPersonalUpdates raw "$installed")" == true ]]
old="$(plutil -extract CFBundleVersion raw "$installed")"
build="$(plutil -extract CFBundleVersion raw Direct/Info.plist)"
[[ "$old" =~ ^[1-9][0-9]*$ && "$build" =~ ^[1-9][0-9]*$ && "$build" -gt "$old" ]]
mkdir -p -m 700 "$root"
[[ ! -L "$root" && -O "$root" && ! -e "$root/$build" ]] || { echo "Unsafe root or build already published." >&2; exit 1; }
chmod 700 "$root"
if [[ -e "$root/latest" ]]; then
    [[ "$(cat "$root/latest")" == "$old" ]] || { echo "Install the previous personal release first." >&2; exit 1; }
fi
stage="$(mktemp -d "$root/.publish.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
# Only accept the push workflow for the exact local commit, never a PR or an arbitrary artifact.
for attempt in {1..12}; do
    run="$(gh api "repos/$repo/actions/runs?event=push&head_sha=$sha" \
        --jq ".workflow_runs | map(select(.head_branch==\"$branch\" and .path==\".github/workflows/verify.yml\" and .head_sha==\"$sha\" and .head_repository.full_name==\"$repo\")) | first | .id // empty")"
    [[ -z "$run" ]] || break
    sleep 5
done
[[ "$run" =~ ^[0-9]+$ ]] || { echo "No matching Verify run." >&2; exit 1; }
echo "Checking macOS CI run $run for $sha"
for attempt in {1..75}; do
    status="$(gh api "repos/$repo/actions/runs/$run" --jq '.conclusion // .status')"
    case "$status" in
        success) break ;;
        in_progress|queued|waiting|pending|requested) sleep 10 ;;
        *) echo "Verify ended: $status" >&2; exit 1 ;;
    esac
done
[[ "$status" == success ]]
meta="$(gh api "repos/$repo/actions/runs/$run/artifacts" --jq ".artifacts | map(select(.name==\"personal-input-$sha\" and .expired==false and .workflow_run.head_sha==\"$sha\")) | if length==1 then .[0] | [.id,.digest] | @tsv else empty end")"
read -r artifact digest <<< "$meta"
[[ "$artifact" =~ ^[0-9]+$ && "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
gh api "repos/$repo/actions/artifacts/$artifact/zip" > "$stage/input.zip"
echo "${digest#sha256:}  $stage/input.zip" | shasum -a 256 -c -
[[ "$(unzip -Z1 "$stage/input.zip")" == NativePlayDirect ]]
unzip -p "$stage/input.zip" NativePlayDirect > "$stage/NativePlayDirect"
[[ "$(git rev-parse HEAD)" == "$sha" && -z "$(git status --porcelain)" ]]
export SPARKLE="${SPARKLE:-$root/tools}"
bash scripts/sparkle.sh "$SPARKLE"
[[ "$("$SPARKLE/bin/generate_keys" --account io.github.othercat.native-airplay-bar.direct.personal -p)" == "$(plutil -extract SUPublicEDKey raw "$installed")" ]]
app="$stage/NativePlayDirect.app"
bash scripts/sign-personal.sh "$stage/NativePlayDirect" "$live" "$app"
"${PYTHON:-$HOME/CodexTools/python/bin/python}" Tests/mcp.py "$app/Contents/MacOS/NativePlayDirect"
ditto -c -k --sequesterRsrc --keepParent "$live" "$stage/previous.zip"
bash scripts/package.sh "$stage/$build" "$stage/previous.zip" "$app"
# Check with the actual installed Sparkle host before switching the live feed.
echo "$build" > "$stage/latest"
xcrun swiftc -swift-version 5 -F "$SPARKLE" -Xlinker -rpath -Xlinker "$SPARKLE" Direct/PersonalFeed.swift Tests/personal.swift -o "$stage/check-feed"
"$stage/check-feed" "$live" "$stage" "$build"
[[ "$(plutil -extract CFBundleVersion raw "$installed")" == "$old" ]]
printf 'commit=%s\nrun=%s\nartifact=%s\ninput=%s\nfrom=%s\nto=%s\n' "$sha" "$run" "$artifact" "$digest" "$old" "$build" > "$stage/$build/build.txt"
[[ ! -e "$root/$build" ]]
mv "$stage/$build" "$root/$build"
mv -f "$stage/latest" "$root/latest"
echo "Published personal update $old -> $build locally. Installed application unchanged."
