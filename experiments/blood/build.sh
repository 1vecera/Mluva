#!/bin/sh
# Builds Mluva in Blood into build/. Run tools/setup once before.
set -eu
cd "$(dirname "$(readlink -f "$0")")"
mkdir -p build
tools/blood build mluva.main -o build/mluva-blood
fonts=../../rust/mluva-gtk/resources/fonts
cp $fonts/JetBrainsMono-*.ttf $fonts/OFL.txt build/
rm -rf build/phone; cp -r phone/web build/phone
