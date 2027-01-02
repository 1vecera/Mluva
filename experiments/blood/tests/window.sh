#!/bin/sh
# Pictures of the main window: `private.sh OUT tests/window.sh`. Commands come from $STEPS, one per word, where
# `=name` takes the picture name.png, `+keys` presses keys with wtype, `:text` types text, `%name` what the file OUT/name holds, `@x,y` clicks there and `~n` turns the wheel.
# SEED=1 starts with invented conversations, WELCOME=1 with the first-start steps.
# SCRIPTS=1 (with SEED=1) adds a conversation in many scripts and a long Chinese one.
mkfifo "$OUT/pointer"; python3 "$(dirname "$0")/pointer.py" <"$OUT/pointer" & exec 9>"$OUT/pointer"
[ -z "${SEED:-}" ] || python3 "$(dirname "$0")/seed.py" "$XDG_DATA_HOME/mluva-blood"
[ -z "${SCRIPTS:-}" ] || python3 "$(dirname "$0")/scripts.py" "$XDG_DATA_HOME/mluva-blood"
conf="$XDG_CONFIG_HOME/mluva-blood"; mkdir -p "$conf"; chmod 700 "$conf"
[ -n "${WELCOME:-}" ] || echo '{"welcome_completed": true}' >"$conf/config.json"
"$APP" >"$OUT/app.log" 2>&1 & app=$!
# The window has the keyboard only while there is one.
wtype -s 60000 & typist=$!
sleep "${START:-2.5}"
for step in $STEPS; do
  case $step in
    =*) sleep 0.5; grim "$OUT/${step#=}.png" ;;
    +*) wtype $(echo "${step#+}" | sed 's/_/ /g') ;;
    :*) wtype "${step#:}" ;;
    %*) wtype "$(cat "$OUT/${step#%}")" ;;
    @*) echo "click $(echo "${step#@}" | tr , ' ')" >&9; sleep 0.2 ;;
    ~*) echo "wheel ${step#\~}" >&9; sleep 0.2 ;;
    *) "$APP" "$step" ;;
  esac
  sleep 0.3
done
ps -o rss=,pcpu= -p "$app" > "$OUT/usage.txt"
"$APP" quit; kill "$typist"; sleep 0.5
