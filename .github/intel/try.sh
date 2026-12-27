#!/bin/bash
# Draws letters on this Mac and says whether they come out whole.
mkdir -p out; echo "$(sw_vers -productVersion) on $(uname -m)"
clang -w -fobjc-arc -framework Metal -framework AppKit -framework CoreText letters.m -o letters && perl -e 'alarm 120; exec @ARGV' ./letters
