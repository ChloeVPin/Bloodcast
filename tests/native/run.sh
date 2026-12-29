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
clang -fobjc-arc -framework AppKit -framework CoreText -framework QuartzCore -framework UniformTypeIdentifiers tests/native/settings.m native/mac/type.m native/mac/liquid.m -o "$tmp/settings"
clang -fobjc-arc -framework AppKit -framework QuartzCore -framework AVFoundation tests/native/films.m native/mac/films.m -o "$tmp/films"
clang -fobjc-arc -framework AppKit -framework QuartzCore tests/native/liquid.m native/mac/liquid.m -o "$tmp/liquid"
clang -Wall -Wextra -Werror tests/native/swing.c native/linux/liquid.c -o "$tmp/swing"
"$tmp/layouts"
"$tmp/liquid"
"$tmp/swing"
"$tmp/menu_bar" "$tmp/languages"
"$tmp/settings" "$tmp/languages"
mkdir "$tmp/home"
CFFIXED_USER_HOME="$tmp/home" "$tmp/films"
