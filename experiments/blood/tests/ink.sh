#!/bin/sh
# Drawing on the screen while dictating, on the private desktop: SCENE=ink.sh stage.sh. A stand-in answers for Hyprland.
# SECOND=1 adds a second screen on the right and draws the circle there, the pin on the first one.
export HYPRLAND_INSTANCE_SIGNATURE=stand-in
conf="$XDG_CONFIG_HOME/mluva-blood"; data="$XDG_DATA_HOME/mluva-blood"; mkdir -p -m 700 "$conf" "$data"
here=$(dirname "$(readlink -f "$0")")
echo '{"welcome_completed": true, "microphone_target": null}' >"$conf/config.json"
echo "300 300" >"$XDG_RUNTIME_DIR/pointer"
python3 "$here/seed.py" "$data"
python3 "$here/hyprland.py" >"$OUT/hyprland.log" 2>&1 & hypr=$!
right=0
[ -z "${SECOND:-}" ] || { swaymsg -q output HEADLESS-1 position 0 0; swaymsg -q create_output; swaymsg -q output HEADLESS-2 resolution 1280x800 position 1280 0 bg "#4c566a" solid_color; export SIZE=2560x800; right=1280; }
sleep 1
WAYLAND_DEBUG="${WIRE:-}" "$APP" >"$OUT/app.log" 2>&1 & app=$!
sleep 3
mkfifo "$XDG_RUNTIME_DIR/mouse"; python3 "$here/pointer.py" <"$XDG_RUNTIME_DIR/mouse" & mouse=$!
exec 3>"$XDG_RUNTIME_DIR/mouse"
to() { echo "$1 $2" >"$XDG_RUNTIME_DIR/pointer"; echo "move $1 $2" >&3; sleep 0.02; }
"$APP" press; sleep 0.8
to $((right + 300)) 300; "$APP" ink; sleep 0.3
for i in $(seq 0 36); do to $(awk "BEGIN{a=$i*0.1745; printf \"%d %d\", $right+420+110*cos(a), 260+60*sin(a)}"); done
sleep 0.3; swaymsg -rt get_outputs | jq -c ".[].layer_shell_surfaces" >"$OUT/layers.txt"; grim "$OUT/1-circle.png"; "$APP" ink-up; sleep 0.8; grim "$OUT/2-fading.png"; sleep 0.7
"$APP" ink; to 700 500; "$APP" pin; sleep 0.25; grim "$OUT/3-pin.png"; "$APP" ink-up; sleep 0.8
# The pointer belongs to the windows again.
to 160 126; echo "click 160 126" >&3; sleep 0.4; grim "$OUT/4-free.png"
"$APP" press; sleep 4; grim "$OUT/5-words.png"
cp -r "$data/annotations" "$OUT/"; cp "$data/history.sqlite3" "$OUT/"; wl-paste >"$OUT/clipboard.txt" 2>/dev/null
ls -d "$XDG_RUNTIME_DIR"/mluva-blood* >"$OUT/runtime.txt"
"$APP" quit; wait "$app"; exec 3>&-; kill "$hypr" "$mouse"
