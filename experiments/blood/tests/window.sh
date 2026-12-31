#!/bin/sh
# Pictures of the main window: `private.sh OUT tests/window.sh`. Commands come from $STEPS, one per word,
# where `=name` takes the picture name.png, `+keys` presses keys with wtype and `:text` types text.
"$APP" >"$OUT/app.log" 2>&1 & app=$!
sleep "${START:-2.5}"
for step in $STEPS; do
  case $step in
    =*) sleep 0.5; grim "$OUT/${step#=}.png" ;;
    +*) wtype $(echo "${step#+}" | sed 's/_/ /g') ;;
    :*) wtype "${step#:}" ;;
    *) "$APP" "$step" ;;
  esac
  sleep 0.3
done
ps -o rss=,pcpu= -p "$app" > "$OUT/usage.txt"
"$APP" quit; sleep 0.5
