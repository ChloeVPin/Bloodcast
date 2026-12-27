#!/bin/bash
# The self-check several times over, for the build at hand and for 0.1.3, in turn.
mkdir -p out old; echo "$(sw_vers -productVersion) on $(uname -m)"
clang -w -fobjc-arc -framework AppKit full.m -o full || exit 1
curl -sfL --retry 5 -o old.zip https://github.com/ChloeVPin/Bloodcast/releases/download/v0.1.3/Bloodcast-0.1.3.zip && unzip -q old.zip -d old
for n in 1 2 3 4 5 6; do for t in new old; do
  app=Bloodcast.app; [ $t = old ] && app=old/Bloodcast.app
  rm -rf home fr; mkdir home fr
  HOME=$PWD/home CFFIXED_USER_HOME=$PWD/home BLOODCAST_VERIFY_DIR=$PWD/fr perl -e 'alarm 200; exec @ARGV' $app/Contents/MacOS/bloodcast > out/$t-$n.log 2>&1 & p=$!
  last=; while kill -0 $p 2>/dev/null; do f=$(./full see x | sed 's/.*in front: //' | tail -1); [ "$f" != "$last" ] && echo "$(date +%T) $f" >> out/$t-$n.front; last=$f; sleep 0.15; done
  wait $p; echo "$t $n: exit $?, passed $(grep -c PASS out/$t-$n.log), failed $(grep -c FAIL out/$t-$n.log)"
  if grep -q FAIL out/$t-$n.log; then grep -E "FAIL|trap" out/$t-$n.log | head -20; echo "   in front, in turn: $(tr '\n' ',' < out/$t-$n.front)"; fi
done; done
exit 0
