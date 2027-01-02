#!/bin/sh
# The first-start steps, a key that the keyring does not take, and a local model that is not there, on the private desktop.
mkfifo "$OUT/pointer"; python3 "$(dirname "$0")/pointer.py" <"$OUT/pointer" & exec 9>"$OUT/pointer"
conf="$XDG_CONFIG_HOME/mluva-blood"
click() { echo "click $1 $2" >&9; sleep 0.5; }
shot() { sleep 0.3; grim "$OUT/$1.png"; }
find() { "$APP" commands; sleep 0.4; wtype "$1"; sleep 0.3; wtype -k Return; sleep 0.8; }
"$APP" >"$OUT/app.log" 2>&1 & app=$!; wtype -s 120000 & typist=$!; sleep 2.5
click 1111 759; shot 1-no-key
click 700 533; wtype made-up; sleep 0.3; shot 2-typed; click 1111 759; sleep 1; shot 3-not-kept
click 300 472; shot 4-local; click 1111 759; shot 5-no-model
"$APP" quit; wait "$app"; cp "$conf/config.json" "$OUT/after-welcome.json" 2>/dev/null
mkdir -p -m 700 "$conf"; echo '{"welcome_completed": true}' >"$conf/config.json"
"$APP" >"$OUT/app.log" 2>&1 & app=$!; sleep 2.5
find "provider litellm"; click 327 415; shot 6-local-draft
find "incognito"; click 977 439; sleep 0.5; cp "$conf/config.json" "$OUT/draft.json"
find "welcome"; shot 7-again; "$APP" show; shot 8-shown
"$APP" quit; wait "$app"; kill "$typist"
