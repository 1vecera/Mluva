#!/bin/sh
# What must not lose words when something breaks, on the private desktop: SCENE=trouble.sh stage.sh. Results in trouble.txt.
export HYPRLAND_INSTANCE_SIGNATURE=stand-in
here=$(dirname "$(readlink -f "$0")"); conf="$XDG_CONFIG_HOME/mluva-blood"; data="$XDG_DATA_HOME/mluva-blood"; db="$data/history.sqlite3"
mkdir -p -m 700 "$conf" "$data"; echo '{"welcome_completed": true}' >"$conf/config.json"
say() { echo "$1: $2" >>"$OUT/trouble.txt"; }
rows() { sqlite3 "$db" 'select count(*) from transcription_history'; }
phase() { "$APP" watch & w=$!; sleep 0.4; kill $w; }
words() { wl-paste 2>/dev/null | cut -c1-40; }
mic() { pgrep -P "$app" python3 | head -1; }
echo "300 300" >"$XDG_RUNTIME_DIR/pointer"; python3 "$here/hyprland.py" >>"$OUT/hyprland.log" 2>&1 & hypr=$!
wtype -s 120000 & typist=$!
mkfifo "$XDG_RUNTIME_DIR/mouse"; python3 "$here/pointer.py" <"$XDG_RUNTIME_DIR/mouse" & mouse=$!
exec 3>"$XDG_RUNTIME_DIR/mouse"; sleep 1

"$APP" >"$OUT/app.log" 2>&1 & app=$!; sleep 3
"$APP" toggle; sleep 3; kill -9 "$(mic)"; sleep 3
say "microphone dies, words kept" "$(words) | rows $(rows)"; grim "$OUT/1-microphone.png"
"$APP" toggle; sleep 2; "$APP" toggle; "$APP" press; sleep 5
say "key while recognising" "$(phase)"
echo "click 500 115" >&3; sleep 0.5; wtype "Typed at the very end"; grim "$OUT/4-typed.png"; "$APP" quit; wait "$app"
say "edit before quitting" "$(sqlite3 "$db" .dump | grep -c 'Typed at the very end') row"

mv "$db" "$OUT/history.sqlite3"; rm -f "$db"-*; mkdir "$db"; wl-copy nothing
"$APP" >>"$OUT/app.log" 2>&1 & app=$!; sleep 3; grim "$OUT/2-no-history.png"
"$APP" toggle; sleep 3; "$APP" toggle; sleep 3
say "history cannot open" "$(words)"; grim "$OUT/3-no-history-words.png"
"$APP" toggle; sleep 2; echo "--- killed" >>"$OUT/hyprland.log"; kill -9 "$app"; sleep 1.5
say "after a kill" "$(sed '1,/--- killed/d' "$OUT/hyprland.log" | cut -c1-160 | tr '\n' ' ')"; pgrep -f "$APP guard" >>"$OUT/trouble.txt"
exec 3>&-; kill "$hypr" "$typist" "$mouse"
