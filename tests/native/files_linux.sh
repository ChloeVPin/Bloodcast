#!/bin/sh
# Checks how files are found on Linux, in a home folder of its own. It needs no desktop.
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cc=${CC:-$(command -v clang-21 || command -v clang-20 || command -v clang-19 || echo clang)}
mkdir "$tmp/home"
# Only link the parts that finding files uses.
# shellcheck disable=SC2046
"$cc" -std=gnu23 -Wall -Wextra -ffunction-sections -fdata-sections -Wl,--gc-sections -Wl,-z,muldefs $(pkg-config --cflags dbus-1) \
    tests/native/files_linux.c native/linux/base.c native/linux/desktop.c native/linux/dates.c native/linux/facts.c native/linux/texts.c -pthread -lm -o "$tmp/files"
XDG_CACHE_HOME="$tmp/cache" "$tmp/files" "$tmp/home"
