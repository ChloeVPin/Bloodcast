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
clang -fobjc-arc -framework AppKit -framework CoreText -framework CoreImage -framework QuartzCore -framework UniformTypeIdentifiers tests/native/settings.m native/mac/type.m native/mac/liquid.m native/mac/accent.m -o "$tmp/settings"
clang -fobjc-arc -framework AppKit -framework QuartzCore -framework AVFoundation tests/native/films.m native/mac/films.m -o "$tmp/films"
clang -fobjc-arc -framework AppKit -framework QuartzCore tests/native/liquid.m native/mac/liquid.m -o "$tmp/liquid"
mkdir -p "$tmp/Accent.app/Contents/MacOS" "$tmp/Accent.app/Contents/Resources"
clang -fobjc-arc -framework AppKit -framework QuartzCore tests/native/accent.m native/mac/accent.m -o "$tmp/Accent.app/Contents/MacOS/accent"
cp assets/Assets.car "$tmp/Accent.app/Contents/Resources/"
plutil -create xml1 "$tmp/Accent.app/Contents/Info.plist"
for pair in CFBundleExecutable=accent CFBundleIdentifier=io.github.chloevpin.bloodcast.accent CFBundlePackageType=APPL "$(sed -n 's/.*<key>\(NSAccentColorName\)<.key><string>\(.*\)<.string>/\1=\2/p' scripts/make-app.sh)"; do
    plutil -insert "${pair%%=*}" -string "${pair#*=}" "$tmp/Accent.app/Contents/Info.plist"
done
clang -fobjc-arc -framework AppKit tests/native/sharp.m native/mac/sharp.m -o "$tmp/sharp"
clang -Wall -Wextra -Werror tests/native/swing.c native/linux/liquid.c -o "$tmp/swing"
tests/native/install.sh
"$tmp/layouts"
"$tmp/liquid"
accent="$tmp/Accent.app/Contents/MacOS/accent"
"$accent" -AppleAccentColor 3 62BA46 0
"$accent" -AppleAccentColor 2 FFC600 0
# What this Mac is set to is no matter here, so the color of Bloodcast is only looked at where none was chosen.
defaults read -g AppleAccentColor >/dev/null 2>&1 || "$accent" C8152F 1
"$tmp/sharp"
"$tmp/swing"
"$tmp/menu_bar" "$tmp/languages"
"$tmp/settings" "$tmp/languages"
mkdir "$tmp/home"
CFFIXED_USER_HOME="$tmp/home" "$tmp/films"
