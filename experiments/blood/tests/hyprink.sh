#!/bin/sh
# Drawing on a real Hyprland with its own keys and pointer: SCENE=hyprink.sh HYPR=1 stage.sh. Shift draws, Shift and a click pin.
conf="$XDG_CONFIG_HOME/mluva-blood"; data="$XDG_DATA_HOME/mluva-blood"; mkdir -p -m 700 "$conf" "$data"
here=$(dirname "$(readlink -f "$0")")
echo '{"welcome_completed": true, "global_recording_key": "F8"}' >"$conf/config.json"
mkfifo "$OUT/keys" "$OUT/mouse"; python3 "$here/keyboard.py" <"$OUT/keys" & exec 3>"$OUT/keys"
WAYLAND_DISPLAY=$OUTER python3 "$here/pointer.py" <"$OUT/mouse" & exec 4>"$OUT/mouse"; sleep 0.6
python3 "$here/field.py" "$OUT/field.txt" >"$OUT/field.log" 2>&1 &
"$APP" background >"$OUT/app.log" 2>&1 & app=$!; sleep 3
to() { echo "move $1 $2" >&4; sleep 0.02; }
ours() { hyprctl binds -j | jq -c '[.[]|select(.description|test("annot|draw|pin|ink";"i"))|"\(.modmask) \(.key) \(.release)"]'; }
echo "before: $(ours)"; to 300 300; echo tap F8 >&3; sleep 1.5; echo "while recording: $(ours)"
echo down Shift >&3; sleep 0.3
for i in $(seq 0 36); do to $(awk "BEGIN{a=$i*0.1745; printf \"%d %d\", 420+110*cos(a), 260+60*sin(a)}"); done
sleep 0.3; grim "$OUT/1-circle.png"; hyprctl layers -j | jq -c '[.. | .namespace? // empty]'; echo up Shift >&3; sleep 1.5
echo down Shift >&3; sleep 0.3; echo click 700 500 >&4; sleep 0.4; grim "$OUT/2-pin.png"; echo up Shift >&3; sleep 1
echo tap F8 >&3; sleep 4; grim "$OUT/3-words.png"; echo "after: $(ours)"
cp -r "$data/annotations" "$OUT/"; find "$OUT/annotations" -type f; wl-paste | tail -c 400
"$APP" quit; sleep 1; kill -0 "$app" 2>/dev/null && echo "still running"
