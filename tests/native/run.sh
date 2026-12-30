#!/bin/sh
# Small checks of the native code for a Mac that need no app: they open no window and change nothing on this Mac.
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 scripts/texts.py pack "$tmp/languages"
python3 scripts/texts.py permissions "$tmp/said"
find "$tmp/said" -name InfoPlist.strings -exec plutil -lint -s {} +
clang -fobjc-arc -framework AppKit -framework Carbon tests/native/layouts.m -o "$tmp/layouts"
clang -fobjc-arc -framework AppKit -framework CoreText tests/native/menu_bar.m native/mac/type.m -o "$tmp/menu_bar"
clang -fobjc-arc -framework AppKit -framework CoreText -framework QuartzCore -framework UniformTypeIdentifiers tests/native/settings.m native/mac/type.m -o "$tmp/settings"
clang -fobjc-arc -framework AppKit -framework QuartzCore -framework AVFoundation tests/native/films.m native/mac/films.m -o "$tmp/films"
clang -fobjc-arc -Wno-unused-function -framework AppKit -framework CoreServices -framework QuickLookThumbnailing -framework QuickLookUI -framework UniformTypeIdentifiers -framework Vision -framework ImageIO -Wl,-undefined,dynamic_lookup tests/native/files.m -o "$tmp/files"
"$tmp/files"
"$tmp/layouts"
"$tmp/menu_bar" "$tmp/languages"
"$tmp/settings" "$tmp/languages"
mkdir "$tmp/home"
CFFIXED_USER_HOME="$tmp/home" "$tmp/films"
