#!/bin/sh
# Download the Blood release that Bloodcast is built with into the folder $1, and check it against the
# checksum below. Prints the folder to put on PATH.
set -eu
VERSION=0.0.23
SHA256=f211878a859e2c230a952092a10b07979783afc18d68ab321f4ea927c3e34355
DIR=${1:?usage: get-blood.sh FOLDER}
mkdir -p "$DIR"
ARCHIVE="$DIR/blood.tar.gz"
curl --fail --silent --show-error --location --proto '=https' --retry 3 --output "$ARCHIVE" \
    "https://github.com/anomalyco/blood/releases/download/v$VERSION/blood-$VERSION-macos-arm64.tar.gz"
echo "$SHA256  $ARCHIVE" | shasum -a 256 --check --status || { echo "get-blood.sh: wrong checksum" >&2; exit 1; }
tar -xzf "$ARCHIVE" -C "$DIR"
rm "$ARCHIVE"
BLOOD=$(find "$DIR" -maxdepth 3 -type f -name blood -perm -u+x | head -1)
[ -n "$BLOOD" ] || { echo "get-blood.sh: no blood in the archive" >&2; exit 1; }
dirname "$BLOOD"
