#!/bin/bash
# Starts the app on this Mac, says where it is if it does not finish, and keeps what it drew.
mkdir -p out home frames; bin=Bloodcast.app/Contents/MacOS/bloodcast
echo "$(sw_vers -productVersion) on $(uname -m), $(sysctl -n machdep.cpu.brand_string)"
system_profiler SPDisplaysDataType | head -30
clang -w -fobjc-arc -framework Metal -framework Foundation -framework CoreGraphics blit.m -o blit && perl -e 'alarm 60; exec @ARGV' ./blit
HOME=$PWD/home CFFIXED_USER_HOME=$PWD/home BLOODCAST_VERIFY_DIR=$PWD/frames $bin > out/app.log 2>&1 &
pid=$!
for at in 5 20; do sleep $at; kill -0 $pid 2>/dev/null || break; sample $pid 3 -file out/sample-$at.txt > /dev/null 2>&1; screencapture -x out/screen-$at.png; ps -o pid,stat,time,rss -p $pid; done
for i in $(seq 100); do kill -0 $pid 2>/dev/null || break; sleep 1; done
kill -9 $pid 2>/dev/null; wait $pid; echo "exit $?"
cat out/app.log; echo "---- main thread"; f=$(ls -t out/sample-*.txt | head -1); grep -n -A60 'Call graph' "$f" | cut -c1-170
log show --last 4m --style compact --predicate 'process == "bloodcast" AND messageType >= 16' 2>/dev/null | tail -30 | cut -c1-260
