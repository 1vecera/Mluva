#!/bin/sh
# Starts Mluva in Blood beside the installed one. Hold F8 and speak; let go and the words are pasted.
# The F8 binding lives only in the running Hyprland, for as long as this script does.
set -eu
here=$(dirname "$(readlink -f "$0")")
app="$here/build/mluva-blood"
[ -x "$app" ] || { echo "build it first: $here/tools/setup && $here/build.sh" >&2; exit 1; }
key=${MLUVA_BLOOD_KEY:-F8}
case $key in F9|F10|F12|F7|"SHIFT + F9") echo "$key belongs to the installed Mluva" >&2; exit 1 ;; esac
unbind='for _, b in ipairs(_G.mluva_blood_binds or {}) do b:remove() end; _G.mluva_blood_binds = nil'
trap 'hyprctl eval "$unbind" >/dev/null || :' EXIT
trap 'exit 130' INT TERM
hyprctl eval "$unbind; _G.mluva_blood_binds = {
  hl.bind('$key', hl.dsp.exec_cmd('$app press'), { description = 'Mluva Blood: hold to speak' }),
  hl.bind('$key', hl.dsp.exec_cmd('$app release'), { release = true }) }" >/dev/null
echo "Mluva in Blood: hold $key and speak. Ctrl+C here ends it."
"$app"
