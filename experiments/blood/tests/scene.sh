#!/bin/sh
# Runs inside the private desktop started by stage.sh.
python3 "$(dirname "$0")/field.py" "$OUT/field.txt" >"$OUT/field.log" 2>&1 &
"$APP" background >"$OUT/app.log" 2>&1 & app=$!
sleep 3
grim "$OUT/0-idle.png"
wtype -M logo -P F8 -s "$HOLD" -p F8 -m logo &
sleep 1.5; grim "$OUT/1-start.png"
sleep "$(awk "BEGIN{print $HOLD/1000 - 2}")"; grim "$OUT/2-words.png"
sleep 0.8; grim "$OUT/3-released.png"
sleep 4; grim "$OUT/4-landed.png"
ps -o rss=,pcpu= -p "$app" > "$OUT/usage.txt"
"$APP" quit; sleep 1
kill -0 "$app" 2>/dev/null && echo "still running after quit" >> "$OUT/app.log"
