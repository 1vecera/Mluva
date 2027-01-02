#!/bin/sh
# An agent that goes away before its message: the desktop is told. SCENE=unsent.sh stage.sh; notifications.txt has what
# `notify-send` was given, by a stand-in for it.
here=$(dirname "$0"); fake="$XDG_RUNTIME_DIR"; mkdir -p "$HOME/.claude" "$XDG_CONFIG_HOME/mluva-blood" "$OUT/bin"
ln -s "$HOME/.claude" "$fake/claude"; ln -s . "$fake/runtime"; chmod 700 "$XDG_CONFIG_HOME/mluva-blood"
printf '#!/bin/sh\nprintf "%%s|" "$@" >>"%s/notifications.txt"\n' "$OUT" >"$OUT/bin/notify-send"; chmod +x "$OUT/bin/notify-send"
echo '{"welcome_completed": true}' >"$XDG_CONFIG_HOME/mluva-blood/config.json"
echo '{"enabled": true}' >"$XDG_CONFIG_HOME/mluva-blood/agent-voice.json"
python3 "$here/../agents/tests/fake_agents.py" claude "$fake" queues >"$OUT/agent.txt" 2>&1 & agent=$!
PATH="$OUT/bin:$PATH" "$APP" background >"$OUT/app.log" 2>&1 & app=$!
sleep 3; "$APP" agents select "$("$APP" agents list | jq -r '.recipients[0].session')"
"$APP" agents record; sleep 3; kill "$agent"; "$APP" agents record; sleep 7; "$APP" agents status
"$APP" quit; wait "$app"; cat "$OUT/notifications.txt"
