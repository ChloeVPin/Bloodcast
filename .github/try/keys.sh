# Real key presses, sourced by again.sh. $1 is the app to try.
see() { ./full see "$1" | sed 's/.*Bloodcast on screen/Bloodcast on screen/' | grep -v palette | sed "s/^/$(printf '%-44s' "$1")/"; }
clang -w -fobjc-arc -framework AppKit full.m -o full && clang -w -fobjc-arc -framework AppKit thief.m -o thief
curl -sfL --retry 5 -o old.zip https://github.com/ChloeVPin/Bloodcast/releases/download/v0.1.3/Bloodcast-0.1.3.zip && unzip -q old.zip -d old
for t in new old; do
  echo "== keys, $t"; rm -rf ~/.bloodcast; [ $t = new ] && open Bloodcast.app || open old/Bloodcast.app
  sleep 5; ./full key 53 0; sleep 1
  for ms in 30 100 250; do ./full key 49 0x80000; sleep 1.5; ./thief $ms; sleep 1.2; see "after $ms ms without the keyboard"; ./full key 53 0; sleep 1; see "   Esc reaches it, so it goes"; ./full key 53 0; sleep 0.5; done
  ./full key 49 0x80000; sleep 1.5; ./thief 3000 & sleep 1.5; see "another window keeps the keyboard"; wait %2 2>/dev/null; sleep 2; ./full key 53 0; sleep 1
  ./full key 49 0x80000; sleep 1.5; see "open"; ./full key 49 0x100000; sleep 1.5; see "Spotlight opened over it"; screencapture -x out/spot-$t.png; ./full key 53 0; sleep 0.5; ./full key 53 0; sleep 1; ./full key 53 0; sleep 1
  ./full key 49 0x80000; sleep 1.5; open -a TextEdit; sleep 2; see "another app opened"; pkill -x TextEdit; sleep 1
  pkill -x bloodcast; sleep 2
done
