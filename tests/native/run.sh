#!/bin/sh
# Small checks of the native code for a Mac that need no app: they open no window that can be seen and change nothing on this Mac.
set -eu
cd "$(dirname "$0")/../.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 scripts/texts.py pack "$tmp/languages"
python3 scripts/texts.py permissions "$tmp/said"
find "$tmp/said" -name InfoPlist.strings -exec plutil -lint -s {} +
clang -fobjc-arc -framework AppKit -framework Carbon tests/native/layouts.m -o "$tmp/layouts"
clang -fobjc-arc -framework AppKit -framework CoreText tests/native/menu_bar.m native/mac/type.m -o "$tmp/menu_bar"
clang -fobjc-arc -framework AppKit -framework CoreText -framework CoreImage -framework QuartzCore -framework UniformTypeIdentifiers tests/native/settings.m native/mac/type.m native/mac/liquid.m native/mac/red.m -o "$tmp/settings"
clang -fobjc-arc -framework AppKit -framework QuartzCore -framework AVFoundation tests/native/films.m native/mac/films.m -o "$tmp/films"
clang -fobjc-arc -framework AppKit -framework QuartzCore tests/native/liquid.m native/mac/liquid.m -o "$tmp/liquid"
clang -fobjc-arc -framework AppKit -framework CoreImage -framework QuartzCore tests/native/red.m -o "$tmp/red"
clang -fobjc-arc -framework AppKit tests/native/sharp.m native/mac/sharp.m -o "$tmp/sharp"
clang -Wall -Wextra -Werror tests/native/swing.c native/linux/liquid.c -o "$tmp/swing"
tests/native/install.sh
"$tmp/layouts"
"$tmp/liquid"
"$tmp/red"
"$tmp/sharp"
"$tmp/swing"
"$tmp/menu_bar" "$tmp/languages"
"$tmp/settings" "$tmp/languages"
mkdir "$tmp/home"
CFFIXED_USER_HOME="$tmp/home" "$tmp/films"
