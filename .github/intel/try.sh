#!/bin/bash
# Draws letters with Blood's own shader on this Mac and says whether they come out whole.
mkdir -p out; echo "$(sw_vers -productVersion) on $(uname -m)"
for f in ui_types.metal.inc shaders.metal.inc shaders.metallib; do curl -sfLO "https://raw.githubusercontent.com/anomalyco/blood/v0.0.23/pkg/ui/mac/$f" || exit 1; done
clang -w -fobjc-arc -framework Metal -framework AppKit -framework CoreText ink.m -o ink && perl -e 'alarm 120; exec @ARGV' ./ink
