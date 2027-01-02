#!/bin/sh
# The recorder is dragged, scrolled and back in its place for the next recording: SCENE=drag.sh stage.sh, also with HYPR=1.
T=$(dirname "$0")
[ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] && hyprctl eval 'hl.config({decoration={rounding=8}})'
mkfifo $OUT/p; python3 $T/pointer.py <$OUT/p & exec 9>$OUT/p
"$APP" background >$OUT/app.log 2>&1 & sleep 3
where() { [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ] && hyprctl layers | grep -i mluva || swaymsg -rt get_outputs | jq -c '.[].layer_shell_surfaces'; }
"$APP" press; sleep 9; where; grim $OUT/1.png
echo "move 640 700" >&9; sleep 0.3; echo down >&9; for i in $(seq 1 30); do echo "move $((640+i*8)) $((700-i*10))" >&9; sleep 0.01; done; sleep 0.3; where; echo up >&9; sleep 0.3; grim $OUT/2.png
echo "wheel -3" >&9; sleep 1.5; grim $OUT/3.png
exec 9>&-; "$APP" press; sleep 3; "$APP" press; sleep 2; where; "$APP" cancel; sleep 1; "$APP" quit; sleep 0.5; cat $OUT/app.log
