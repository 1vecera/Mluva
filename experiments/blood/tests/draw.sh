#!/bin/sh
# Drawing with the real keys on a real Hyprland: HYPR=1 LIMIT=110 SCENE=draw.sh stage.sh. A stroke, a pin, the delivered
# text, and the bindings after a crash, with a conflict and with another key. The result is in script.log.
T=$(dirname "$0")
mkdir -p $XDG_CONFIG_HOME/mluva-blood; C=$XDG_CONFIG_HOME/mluva-blood; echo '{"welcome_completed": true}' > $C/config.json
foot sh -c 'cat >/dev/null' 2>/dev/null & sleep 1
mkfifo $OUT/p; python3 $T/pointer.py <$OUT/p & exec 9>$OUT/p
to() { echo "move $1 $2" >&9; sleep 0.02; }
ours() { hyprctl -j binds | jq -c '[.[]|select(.description|test("annotate"))|.key+"/"+(.modmask|tostring)]'; }
mkfifo $OUT/k; python3 $T/keyboard.py <$OUT/k & exec 7>$OUT/k; sleep 0.5
"$APP" background >$OUT/app.log 2>&1 & app=$!; sleep 3
to 300 300; echo "before: $(ours)"; "$APP" press; sleep 1.5; echo "recording: $(ours)"
echo down Shift >&7; sleep 0.4
for i in $(seq 0 36); do to $(awk "BEGIN{a=$i*0.1745; printf \"%d %d\", 420+110*cos(a), 260+60*sin(a)}"); done; sleep 0.2; grim $OUT/1.png
to 700 500; echo "click 700 500" >&9; sleep 0.3; grim $OUT/2.png; echo up Shift >&7; sleep 1.6; grim $OUT/3.png
"$APP" press; sleep 4; echo "after: $(ours)"; wl-paste; find $XDG_DATA_HOME/mluva-blood/annotations -type f
echo "raw: $(ls -d $XDG_RUNTIME_DIR/mluva-blood-annotation* 2>/dev/null)"
cat $XDG_DATA_HOME/mluva-blood/annotations/*/summary.md
for p in $(find $XDG_DATA_HOME/mluva-blood/annotations -name '0*.png' -o -name sheet.png); do cp $p $OUT/; done
echo "== crash"; "$APP" press; sleep 1.5; echo "recording: $(ours) $(ls -d $XDG_RUNTIME_DIR/mluva-blood-annotation*|wc -l)"; kill -9 $app; sleep 1.5; echo "killed: $(ours) $(ls -d $XDG_RUNTIME_DIR/mluva-blood-annotation* 2>/dev/null|wc -l)"
echo "== conflict"; hyprctl eval 'hl.bind("SHIFT + mouse:272", hl.dsp.exec_cmd("true"), {description="Select"})'
"$APP" background >$OUT/app2.log 2>&1 & sleep 3; "$APP" press; sleep 1.5; echo "recording: $(ours)"; "$APP" show; sleep 1; grim $OUT/4.png; "$APP" cancel; sleep 1; "$APP" quit; sleep 1
echo "== key alone"; hyprctl reload >/dev/null; sleep 0.5; hyprctl eval 'hl.bind("Shift_L", hl.dsp.exec_cmd("true"), {description="Mine"})'; hyprctl -j binds | jq -c ".[]|[.key,.modmask]"
"$APP" background >$OUT/app4.log 2>&1 & sleep 3; "$APP" press; sleep 1.5; echo "recording: $(ours)"; "$APP" quit; sleep 1; hyprctl reload >/dev/null; sleep 0.5
echo "== super"; echo '{"enabled":true,"modifier":"super"}' > $C/screen-annotations.json
"$APP" background >$OUT/app3.log 2>&1 & sleep 3; "$APP" press; sleep 1.5; echo "recording: $(ours)"; "$APP" quit; sleep 1.5; echo "quit: $(ours)"; cat $OUT/app*.log
