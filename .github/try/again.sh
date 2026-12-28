#!/bin/bash
# The self-check several times over, with a record of who has the keyboard. Prints what came before the first failure.
mkdir -p out; echo "$(sw_vers -productVersion) on $(uname -m)"
clang -w -fobjc-arc -dynamiclib -framework AppKit who.m -o who.dylib || exit 1
cp -R Bloodcast.app keep.app; . ./keys.sh
rm -rf Bloodcast.app; mv keep.app Bloodcast.app; codesign -f -s - Bloodcast.app 2>/dev/null
for n in $(seq 10); do
  rm -rf home fr; mkdir home fr
  HOME=$PWD/home CFFIXED_USER_HOME=$PWD/home BLOODCAST_VERIFY_DIR=$PWD/fr DYLD_INSERT_LIBRARIES=$PWD/who.dylib Bloodcast.app/Contents/MacOS/bloodcast > out/$n.log 2>&1 & p=$!
  ( sleep 150; kill $p 2>/dev/null ) & wait $p; echo "== $n: exit $?, passed $(grep -c PASS out/$n.log), failed $(grep -c FAIL out/$n.log)"
  l=$(grep -n FAIL out/$n.log | head -1 | cut -d: -f1); [ -n "$l" ] && sed -n "$((l>60?l-60:1)),$((l+3))p" out/$n.log
done
exit 0
