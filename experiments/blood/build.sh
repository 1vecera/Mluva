#!/bin/sh
# Builds Mluva in Blood into build/. Run tools/setup once before.
set -eu
cd "$(dirname "$(readlink -f "$0")")"
mkdir -p build
tools/blood build mluva.main -o build/mluva-blood
cp ../../linux/quickshell/mluva.dictation/fonts/JetBrainsMono-Regular.ttf ../../linux/quickshell/mluva.dictation/fonts/OFL.txt build/
