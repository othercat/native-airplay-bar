#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail
version=2.11.1
digest=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
dest="${1:?Sparkle output directory required}"
mkdir -p "$dest"
cd "$dest"
if [[ ! -f sparkle.tar.xz ]]; then
    curl -fsSL --retry 3 "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o sparkle.download
    mv sparkle.download sparkle.tar.xz
fi
echo "$digest  sparkle.tar.xz" | shasum -a 256 -c -
tar -xf sparkle.tar.xz ./Sparkle.framework ./bin ./LICENSE
codesign --verify --strict --deep Sparkle.framework
