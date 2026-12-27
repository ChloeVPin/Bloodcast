#!/bin/bash
mkdir -p out; echo "$(sw_vers -productVersion) on $(uname -m)"
clang -w -fobjc-arc -framework AppKit full.m -o full && clang -w -fobjc-arc -dynamiclib -framework AppKit fix.m -o fix.dylib || exit 1
codesign -f -s - Bloodcast.app 2>/dev/null
key() { ./full key "$@"; }
for t in o od ao aod ad; do
  echo "== TRY=$t"; rm -rf ~/.bloodcast full.state full.seen
  TRY=$t DYLD_INSERT_LIBRARIES=$PWD/fix.dylib Bloodcast.app/Contents/MacOS/bloodcast 2> out/$t.log & sleep 4
  key 53 0; sleep 1; ./full & fs=$!; for i in $(seq 40); do grep -q "in full" full.state 2>/dev/null && break; sleep 1; done; sleep 2
  key 49 0x80000; sleep 1.5; key 43 0x100000; sleep 3; ./full see "Settings opened from full screen"; screencapture -x out/$t-0.png
  kill -USR1 $fs; sleep 4; ./full see "back at the full-screen app"
  for n in 1 2; do key 49 0x80000; sleep 2; ./full see "Option-Space, Settings open"; screencapture -x out/$t-$n.png; key 53 0; sleep 1.5; ./full see "   after Esc"; done
  kill $fs; sleep 3; ./full see "full-screen app gone"; screencapture -x out/$t-3.png
  pkill -x bloodcast; sleep 2; cat out/$t.log
done
