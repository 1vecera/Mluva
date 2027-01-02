#!/bin/sh
# The actions of the history on a real Hyprland: HYPR=1 SCENE=past.sh stage.sh. Words land in a field, History pastes them
# there again, recognises the kept sound again and takes a correction. $STEPS has the clicks, as in window.sh.
T=$(dirname "$(readlink -f "$0")"); data="$XDG_DATA_HOME/mluva-blood"
mkdir -p -m 700 "$XDG_CONFIG_HOME/mluva-blood"; echo '{"welcome_completed": true, "audio_retention_policy": "always"}' >"$XDG_CONFIG_HOME/mluva-blood/config.json"
gdbus call --session --dest org.a11y.Bus --object-path /org/a11y/bus --method org.freedesktop.DBus.Properties.Set org.a11y.Status IsEnabled "<true>" >/dev/null
mkfifo "$OUT/p"; WAYLAND_DISPLAY=$OUTER python3 "$T/pointer.py" <"$OUT/p" & exec 9>"$OUT/p"
mkfifo "$OUT/k"; python3 "$T/keyboard.py" <"$OUT/k" & exec 7>"$OUT/k"
GTK_A11Y=atspi python3 "$T/field.py" "$OUT/field.txt" >"$OUT/field.log" 2>&1 &
sleep 1.5; "$APP" background >"$OUT/app.log" 2>&1 & sleep 3
rows() { sqlite3 -readonly "$data/history.sqlite3" "select substr(raw_text,1,30), substr(delivered_text,1,60), delivery_outcome from transcription_history order by created_at" 2>&1 | sed "s/^/  $1: /"; }
"$APP" press; sleep 2.5; "$APP" press; sleep 3; echo "field: $(cat "$OUT/field.txt")"; rows first
"$APP" history; sleep 2; "$APP" show; sleep 0.3; "$APP" history; sleep 1
for step in ${STEPS:-=1}; do
  case $step in
    =*) sleep 0.5; grim "$OUT/${step#=}.png" ;;
    @*) echo "click $(echo "${step#@}" | tr , ' ')" >&9; sleep 0.5 ;;
    ~*) echo "wheel ${step#\~}" >&9; sleep 0.3 ;;
    +*) echo "tap ${step#+}" >&7; sleep 0.3 ;;
    :*) rows "${step#:}"; echo "field: $(cat "$OUT/field.txt")" ;;
    *) "$APP" "$step"; sleep 0.5 ;;
  esac
done
"$APP" quit; sleep 1; cat "$OUT/app.log"
