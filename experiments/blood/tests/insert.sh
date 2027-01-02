#!/bin/sh
# Words into an ordinary field, a field that changed meanwhile, a password field, a field that lost the keyboard and a
# terminal, on a real Hyprland: HYPR=1 SCENE=insert.sh stage.sh. The result is in script.log.
T=$(dirname "$0")
mkdir -p $XDG_CONFIG_HOME/mluva-blood; echo '{"welcome_completed": true}' > $XDG_CONFIG_HOME/mluva-blood/config.json
gdbus call --session --dest org.a11y.Bus --object-path /org/a11y/bus --method org.freedesktop.DBus.Properties.Set org.a11y.Status IsEnabled "<true>" >/dev/null
mkfifo $OUT/k; python3 $T/keyboard.py <$OUT/k & exec 7>$OUT/k; sleep 0.5
mkfifo $OUT/f; GTK_A11Y=atspi python3 $T/fields.py $OUT/fields.txt <$OUT/f >$OUT/field.log 2>&1 & exec 8>$OUT/f
sleep 1.5; "$APP" background >$OUT/app.log 2>&1 & sleep 3
# $1 name, $2 what happens while it records
say() { "$APP" press; sleep 1.5; eval "$2"; sleep 1.5; "$APP" press; sleep 3.5; echo "== $1"; cat $OUT/fields.txt; echo "clipboard: $(wl-paste -n | cut -c1-60)"; "$APP" watch --overlay > $OUT/w & sleep 0.4; kill $!; jq -r .detail $OUT/w; }
say "ordinary field"
echo "type Hello " >&8; sleep 0.5; say "changed while speaking" 'echo "type Hello there " >&8'
echo "type x" >&8; echo secret >&8; sleep 0.5; say "password field"
echo first >&8; sleep 0.5; say "other field in front at the end" 'echo secret >&8'
echo first >&8; sleep 0.5
foot -o colors.alpha=1 sh -c "cat > $OUT/terminal.txt" >$OUT/foot.log 2>&1 & t=$!; sleep 1.5
say "terminal"; grim $OUT/terminal.png; echo tap Return >&7; sleep 0.3; kill $(pgrep -f "^cat$" -P $(pgrep -P $t)) 2>/dev/null; sleep 0.5; echo "terminal got $(wc -l <$OUT/terminal.txt) line: $(cut -c1-60 $OUT/terminal.txt)"
say "first field again"; echo "== the bar's word only copies"
"$APP" record; sleep 2.5; "$APP" record; sleep 3.5; cat $OUT/fields.txt; "$APP" status
"$APP" quit; sleep 1; cat $OUT/app.log
