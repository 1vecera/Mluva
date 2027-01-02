#!/bin/sh
# Builds Mluva in Blood, packs it and installs it for this person: `from-source.sh [--widget] [--gnome] [--autostart]`.
# Run tools/setup once before. `mluva-blood-install uninstall` in the installed folder takes it out again.
set -eu
here=$(cd "$(dirname "$(readlink -f "$0")")/.." && pwd); cd "$here"
./build.sh
tools/blood build install.main -o build/mluva-blood-install
bundle=$(mktemp -d); trap 'rm -rf "$bundle"' EXIT
build/mluva-blood-install pack build widget gnome ../../linux/resources/com.mluva.Linux.svg "$bundle/mluva-blood"
"$bundle/mluva-blood/mluva-blood-install" install "$@"
