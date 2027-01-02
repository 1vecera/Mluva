#!/bin/sh
# Starts Mluva in Blood beside the installed one. Press F8 to start and again to stop, or hold it while you speak;
# the words land in the field you were in. The app binds its keys itself and gives them back when it ends. It goes on
# when this terminal closes; `run.sh quit` ends it, and every other word goes to the running app too.
set -eu
here=$(dirname "$(readlink -f "$0")")
app=$here/build/mluva-blood
[ -x "$app" ] || { echo "build it first: $here/tools/setup && $here/build.sh" >&2; exit 1; }
[ $# = 0 ] || exec "$app" "$@"
if "$app" show 2>/dev/null; then echo "It was running already; its window is open."; exit 0; fi
log=${XDG_STATE_HOME:-$HOME/.local/state}/mluva-blood; mkdir -p "$log"
[ ! -f "$log/log" ] || mv "$log/log" "$log/log.before"
if command -v setsid >/dev/null; then setsid -f "$app" >"$log/log" 2>&1 </dev/null; else nohup "$app" >"$log/log" 2>&1 </dev/null & fi
echo "Mluva in Blood is running. F8 starts and stops, or hold it while you speak. End it with: $0 quit"
