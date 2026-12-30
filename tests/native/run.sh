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
clang -fobjc-arc -framework AppKit -framework CoreText -framework CoreImage -framework QuartzCore -framework UniformTypeIdentifiers tests/native/settings.m native/mac/settings_parts.m native/mac/settings_editor.m native/mac/type.m native/mac/liquid.m native/mac/look.m native/mac/stage.m native/mac/mark.m -o "$tmp/settings"
clang -fobjc-arc -framework AppKit -framework QuartzCore -framework AVFoundation tests/native/films.m native/mac/films.m -o "$tmp/films"
clang -fobjc-arc -framework AppKit -framework QuartzCore tests/native/liquid.m native/mac/liquid.m -o "$tmp/liquid"
clang -fobjc-arc -framework AppKit -framework QuartzCore tests/native/glass.m native/mac/glass.m native/mac/liquid.m -o "$tmp/glass"
mkdir -p "$tmp/Look.app/Contents/MacOS" "$tmp/Look.app/Contents/Resources"
clang -fobjc-arc -framework AppKit -framework QuartzCore tests/native/look.m native/mac/look.m -o "$tmp/Look.app/Contents/MacOS/look"
cp assets/Assets.car "$tmp/Look.app/Contents/Resources/"
plutil -create xml1 "$tmp/Look.app/Contents/Info.plist"
for pair in CFBundleExecutable=look CFBundleIdentifier=io.github.chloevpin.bloodcast.look CFBundlePackageType=APPL "$(sed -n 's/.*<key>\(NSAccentColorName\)<.key><string>\(.*\)<.string>/\1=\2/p' scripts/make-app.sh)"; do
    plutil -insert "${pair%%=*}" -string "${pair#*=}" "$tmp/Look.app/Contents/Info.plist"
done
clang -fobjc-arc -framework AppKit -framework CoreText -framework ImageIO -framework UniformTypeIdentifiers tests/native/drag.m native/mac/drag.m native/mac/type.m -o "$tmp/drag"
clang -fobjc-arc -framework AppKit -framework CoreText -framework ImageIO -framework QuartzCore tests/native/guides.m native/mac/type.m -o "$tmp/guides"
clang -fobjc-arc -framework AppKit tests/native/sharp.m native/mac/sharp.m -o "$tmp/sharp"
clang -fobjc-arc -framework AppKit -framework UniformTypeIdentifiers tests/native/icons.m -o "$tmp/icons"
clang -Wall -Wextra -Werror tests/native/swing.c native/linux/liquid.c -o "$tmp/swing"
clang -std=gnu2x -Wall -Wextra -Werror tests/native/optics.c native/linux/glass.c -o "$tmp/optics"
# What waits for another app, a disk or a server that does not answer. All of these are made up.
hangs="-fobjc-arc -Wno-deprecated-declarations -framework AppKit -framework ApplicationServices"
clang $hangs tests/native/windows.m native/mac/windows.m -o "$tmp/windows"
clang $hangs -framework Carbon tests/native/selected.m native/mac/selected.m -o "$tmp/selected"
clang $hangs -framework ImageIO tests/native/clipboard.m native/mac/clipboard.m -o "$tmp/clipboard"
clang $hangs -framework UniformTypeIdentifiers tests/native/facts.m native/mac/facts.m -o "$tmp/facts"
clang $hangs tests/native/menusearch.m -o "$tmp/menusearch"
clang $hangs tests/native/fetch.m native/mac/fetch.m -o "$tmp/fetch"
clang $hangs -framework AudioToolbox -framework CoreAudio tests/native/system.m native/mac/system.m -o "$tmp/system"
tests/native/install.sh
"$tmp/layouts"
"$tmp/liquid"
"$tmp/glass"
for one in windows selected clipboard facts menusearch fetch system; do "$tmp/$one"; done
look="$tmp/Look.app/Contents/MacOS/look"
"$look" -AppleAccentColor 3 62BA46 0
"$look" -AppleAccentColor 2 FFC600 0
# What this Mac is set to is no matter here, so the color of Bloodcast is only looked at where none was chosen.
defaults read -g AppleAccentColor >/dev/null 2>&1 || "$look" C8152F 1
# Where the check kept how clear glass is.
defaults delete io.github.chloevpin.bloodcast.look >/dev/null 2>&1 || true
"$tmp/drag"
"$tmp/sharp"
"$tmp/guides"
"$tmp/swing"
"$tmp/icons"
"$tmp/optics"
"$tmp/menu_bar" "$tmp/languages"
"$tmp/settings" "$tmp/languages"
mkdir "$tmp/home"
CFFIXED_USER_HOME="$tmp/home" "$tmp/films"
