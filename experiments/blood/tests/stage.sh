#!/bin/sh
# The thin line on a private desktop: a key is held, sound comes in, the words come back, the overlay shows them,
# and they land in a text field. Results go to $1 (default tmp/stage).
# With no ELEVENLABS_API_KEY it talks to the local stand-in server.
set -eu
here=$(dirname "$(readlink -f "$0")")/..
out=${1:-$here/tmp/stage}
export MLUVA_TEST_PCM="${MLUVA_TEST_PCM:?a raw 16 kHz mono PCM file}" HOLD="${HOLD:-5000}"
log=$(mktemp)
url() { while ! grep -m1 '^ws://' "$log"; do sleep 0.2; done; }
if [ -z "${ELEVENLABS_API_KEY:-}" ]; then
  uv run "$here/tests/talker.py" >"$log" 2>&1 & server=$!
  export ELEVENLABS_API_KEY=stand-in-key MLUVA_BLOOD_ENDPOINT="$(url)"
fi
trap 'kill ${server:-} 2>/dev/null || :; rm -f "$log"' EXIT
if [ -n "${HYPR:-}" ]; then
  gcc -shared -fPIC -o "$here/build/shell7.so" "$here/tests/shell7.c"
  cp /usr/bin/sway "$here/build/sway7" # a copy has no special rights, which would keep the library out
  export SWAY="env LD_PRELOAD=$(readlink -f "$here/build/shell7.so") $(readlink -f "$here/build/sway7")"
fi
sh "$here/tests/private.sh" "$out" ${HYPR:+sh "$here/tests/hypr.sh"} sh "$here/tests/${SCENE:-scene.sh}"
echo "field: $(cat "$out/field.txt" 2>/dev/null)"
