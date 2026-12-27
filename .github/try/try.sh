#!/bin/bash
# The palette over a full-screen app while Settings is open: 0.1.2 next to the build at hand.
mkdir -p out old; echo "$(sw_vers -productVersion) on $(uname -m)"
clang -w -fobjc-arc -framework AppKit full.m -o full || exit 1
curl -sfL -o old.zip https://github.com/ChloeVPin/Bloodcast/releases/download/v0.1.2/Bloodcast-0.1.2.zip && unzip -q old.zip -d old
list="new old"; [ "$(uname -m)" = arm64 ] || list=new
key() { ./full key "$@"; }
for t in $list; do
  echo "== $t"; rm -rf ~/.bloodcast full.state full.seen
  [ $t = new ] && open Bloodcast.app || open old/Bloodcast.app
  sleep 4; key 53 0; sleep 1; ./full & fs=$!; for i in $(seq 40); do grep -q "in full" full.state 2>/dev/null && break; sleep 1; done; sleep 2
  key 49 0x80000; sleep 2; ./full see "Option-Space, no Settings"; key 43 0x100000; sleep 3; ./full see "Settings opened"
  kill -USR1 $fs; sleep 4; ./full see "back at the full-screen app"
  for n in 1 2; do key 49 0x80000; sleep 2; ./full see "Option-Space, Settings open"; screencapture -x out/$t-$n.png; key 53 0; sleep 1.5; ./full see "   after Esc"; done
  key 49 0x80000; sleep 0.4; key 53 0; sleep 0.1; key 49 0x80000; sleep 2; ./full see "closed and opened at once"; key 43 0x100000; sleep 3; ./full see "Settings asked for from there"
  kill -USR1 $fs; sleep 3; kill $fs; sleep 3; ./full see "full-screen app gone"; screencapture -x out/$t-3.png
  pkill -x bloodcast; sleep 2
  # Resting after a minute, then Settings alone from the menu bar, then the shortcut
  [ $t = new ] && open Bloodcast.app || open old/Bloodcast.app
  sleep 4; key 53 0; b=$(pgrep -x bloodcast); sleep 75; echo "resting: $(ps -o command= -p $(pgrep -x bloodcast) | grep -c fresh)"
  ./full menu Settings; sleep 3; ./full see "Settings alone, after a rest"
  key 49 0x80000; sleep 2; ./full see "the shortcut then"; screencapture -x out/$t-4.png
  pkill -x bloodcast; sleep 2
done
