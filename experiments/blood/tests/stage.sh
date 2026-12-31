#!/bin/sh
# The thin line on a private, invisible desktop: a key is held, sound comes in, the words come back,
# the overlay shows them, and they land in a text field. Results go to $1 (default tmp/stage).
# With no ELEVENLABS_API_KEY it talks to the local stand-in server.
set -eu
here=$(dirname "$(readlink -f "$0")")/..
out=${1:-$here/tmp/stage}; rm -rf "$out"; mkdir -p "$out/home/.local/state/omarchy/current/theme"; out=$(readlink -f "$out")
run=$(mktemp -d) # short, because a socket path has little room
cp "$HOME/.local/state/omarchy/current/theme/colors.toml" "$out/home/.local/state/omarchy/current/theme/" 2>/dev/null || :
export MLUVA_TEST_PCM="${MLUVA_TEST_PCM:?a raw 16 kHz mono PCM file}" HOLD="${HOLD:-5000}"
url() { while ! grep -m1 '^ws://' "$out/server.log"; do sleep 0.2; done; }
if [ -z "${ELEVENLABS_API_KEY:-}" ]; then
  uv run "$here/speech/tests/fake_scribe.py" >"$out/server.log" 2>&1 & server=$!
  export ELEVENLABS_API_KEY=stand-in-key MLUVA_BLOOD_ENDPOINT="$(url)"
fi
trap 'kill ${server:-} 2>/dev/null || :; rm -rf "$run"' EXIT
cat > "$out/sway.conf" <<C
output HEADLESS-1 resolution 1280x800 bg #3b4252 solid_color
default_border none
bindsym --no-repeat Mod4+F8 exec $here/build/mluva-blood press
bindsym --no-repeat --release Mod4+F8 exec $here/build/mluva-blood release
exec sh $here/tests/scene.sh $out
C
unset DISPLAY WAYLAND_DISPLAY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE
PATH="$here/tests:$PATH" HOME="$out/home" XDG_RUNTIME_DIR="$run" XDG_CONFIG_HOME="$out/home/.config" XDG_CACHE_HOME="$out/home/.cache" \
  WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 GTK_A11Y=none GSK_RENDERER=cairo \
  timeout 60 dbus-run-session -- sway -c "$out/sway.conf" >"$out/sway.log" 2>&1 || :
echo "field: $(cat "$out/field.txt" 2>/dev/null)"
