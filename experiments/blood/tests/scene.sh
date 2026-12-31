#!/bin/sh
# Runs inside the private desktop started by stage.sh.
out=$1; here=$(dirname "$(readlink -f "$0")")/..
python3 "$here/tests/field.py" "$out/field.txt" >"$out/field.log" 2>&1 &
"$here/build/mluva-blood" >"$out/app.log" 2>&1 & app=$!
sleep 3
grim "$out/0-idle.png"
wtype -M logo -P F8 -s "$HOLD" -p F8 -m logo &
sleep 1.5; grim "$out/1-start.png"
sleep "$(awk "BEGIN{print $HOLD/1000 - 2}")"; grim "$out/2-words.png"
sleep 0.8; grim "$out/3-released.png"
sleep 4; grim "$out/4-landed.png"
ps -o rss=,pcpu= -p "$app" > "$out/usage.txt"
"$here/build/mluva-blood" quit; sleep 1
kill -0 "$app" 2>/dev/null && echo "still running after quit" >> "$out/app.log"
swaymsg exit
