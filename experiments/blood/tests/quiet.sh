#!/bin/sh
# An Incognito dictation and a theme change, inside the private desktop: SCENE=quiet.sh stage.sh.
mkdir -p -m 700 "$XDG_CONFIG_HOME/mluva-blood"
echo '{"welcome_completed": true, "incognito_mode": true}' >"$XDG_CONFIG_HOME/mluva-blood/config.json"
"$APP" >"$OUT/app.log" 2>&1 & app=$!
sleep 3; "$APP" toggle; sleep "$(awk "BEGIN{print $HOLD/1000}")"; grim "$OUT/1-recording.png"
"$APP" toggle; sleep 2; grim "$OUT/2-words.png"
sed -i 's/^background.*/background = "#faf4ed"/; s/^foreground.*/foreground = "#464261"/; s/^accent.*/accent = "#d7827e"/; s/^mode.*/mode = "light"/' "$HOME/.local/state/omarchy/current/theme/colors.toml"
sleep 4; grim "$OUT/3-light.png"
find "$XDG_DATA_HOME" "$XDG_CONFIG_HOME" -type f >"$OUT/files.txt"
grep -rl "$(echo dictation that runs)" "$HOME" >"$OUT/kept.txt" 2>/dev/null
"$APP" quit
for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$app" 2>/dev/null || exit 0; sleep 0.3; done
echo "still running three seconds after quit" >> "$OUT/app.log"
