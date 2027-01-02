#!/bin/sh
# The app's keys on a real Hyprland (`HYPR=1 stage.sh`): a short press starts and a second one stops, holding records
# while held, the cancel key cancels, and other programs' keys stay.
mkdir -p -m 700 "$XDG_CONFIG_HOME/mluva-blood"
echo '{"welcome_completed": true, "global_recording_key": "F8"}' >"$XDG_CONFIG_HOME/mluva-blood/config.json"
mkfifo "$OUT/keys"; python3 "$(dirname "$0")/keyboard.py" <"$OUT/keys" & exec 3>"$OUT/keys"; sleep 0.6
hyprctl eval "hl.bind('F9', hl.dsp.exec_cmd('echo F9 >> $OUT/other.txt'))" >/dev/null
gdbus call --session --dest org.a11y.Bus --object-path /org/a11y/bus --method org.freedesktop.DBus.Properties.Set org.a11y.Status IsEnabled "<true>" >/dev/null
GTK_A11Y=atspi python3 "$(dirname "$0")/field.py" "$OUT/field.txt" >"$OUT/field.log" 2>&1 &
"$APP" background >"$OUT/app.log" 2>&1 & app=$!
state() { echo "$1: $(timeout 0.5 "$APP" watch | head -1)"; }
sleep 3; hyprctl binds -j | jq -r '.[]|"\(.modmask) \(.key) \(.release) \(.description)"'
state idle; echo tap F8 >&3; sleep 2; state "after a short press"
grim "$OUT/1-recording.png"; echo tap F8 >&3; sleep 1; state "after the second press"; sleep 2; grim "$OUT/2-done.png"; echo "in the field: $(head -c 60 "$OUT/field.txt")"
echo down F8 >&3; sleep 1.5; state "while held"; echo up F8 >&3; sleep 2; state "after letting go"; sleep 1
echo tap F8 >&3; sleep 1; echo tap ctrl+alt+shift+Escape >&3; sleep 1; state "after cancel"
echo tap shift+F8 >&3; sleep 1.5; grim "$OUT/3-latest.png"; echo tap F9 >&3; sleep 0.3
hyprctl reload >/dev/null; sleep 6; echo tap F8 >&3; sleep 1; state "after a reload of the settings"; echo tap F8 >&3; sleep 2
"$APP" quit; sleep 2; kill -0 "$app" 2>/dev/null && echo "still running"; echo "bound after the end: $(hyprctl binds -j | jq -c '[.[].key]')"; cat "$OUT/other.txt"
