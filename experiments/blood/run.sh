#!/bin/sh
# Starts Mluva in Blood beside the installed one. Press F8 to start and again to stop, or hold it while you speak;
# the words land in the field you were in. The app binds its keys itself and gives them back when it ends.
set -eu
here=$(dirname "$(readlink -f "$0")")
[ -x "$here/build/mluva-blood" ] || { echo "build it first: $here/tools/setup && $here/build.sh" >&2; exit 1; }
exec "$here/build/mluva-blood" "$@"
