#!/bin/bash
# The self-check several times over, with what is in front while it starts.
mkdir -p out; echo "$(sw_vers -productVersion) on $(uname -m)"
clang -w -fobjc-arc -framework AppKit full.m -o full || exit 1
for n in 1 2 3 4 5; do
  rm -rf home fr; mkdir home fr
  HOME=$PWD/home CFFIXED_USER_HOME=$PWD/home BLOODCAST_VERIFY_DIR=$PWD/fr perl -e 'alarm 200; exec @ARGV' Bloodcast.app/Contents/MacOS/bloodcast > out/$n.log 2>&1 & p=$!
  for i in 1 2 3 4 5 6; do sleep 0.7; ./full see "run $n, $i" | grep -v palette; [ $i = 4 ] && screencapture -x out/$n.png; done
  wait $p; echo "run $n: exit $?, passed $(grep -c PASS out/$n.log), failed $(grep -c FAIL out/$n.log)"; grep FAIL out/$n.log
done
exit 0
