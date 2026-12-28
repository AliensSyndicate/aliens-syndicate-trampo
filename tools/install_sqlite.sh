#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
archive=$(mktemp)
trap 'rm -f "$archive"' EXIT
curl -fLsS https://github.com/2shady4u/godot-sqlite/releases/download/v4.9/addons.zip -o "$archive"
echo "95e91b72fe32984a84edaf6357a78753661f37a170cb362f5b948e0ede7c2cb0  $archive" | shasum -a 256 -c -
unzip -qo "$archive"
