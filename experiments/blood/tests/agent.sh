#!/bin/sh
# A whole dictation to an agent, inside the private desktop: SCENE=agent.sh stage.sh. The agent is a stand-in with
# a registry entry and an inbox of its own; what it received ends up in agent.txt.
here=$(dirname "$0"); fake="$XDG_RUNTIME_DIR"; mkdir -p "$HOME/.claude" "$XDG_CONFIG_HOME/mluva-blood"
ln -s "$HOME/.claude" "$fake/claude"; ln -s . "$fake/runtime"
chmod 700 "$XDG_CONFIG_HOME/mluva-blood"
echo '{"welcome_completed": true}' >"$XDG_CONFIG_HOME/mluva-blood/config.json"
echo '{"enabled": true}' >"$XDG_CONFIG_HOME/mluva-blood/agent-voice.json"
python3 "$here/../agents/tests/fake_agents.py" claude "$fake" "${MODE:-queues}" >"$OUT/agent.txt" 2>&1 & agent=$!
"$APP" >"$OUT/app.log" 2>&1 & app=$!
sleep 3; grim "$OUT/0-panel.png"
"$APP" agent; sleep 0.8; grim "$OUT/1-wheel.png"
"$APP" agent; sleep "$(awk "BEGIN{print $HOLD/1000}")"; grim "$OUT/2-recording.png"
"$APP" agent; sleep "${AFTER:-1.4}"; grim "$OUT/3-countdown.png"
for step in ${THEN:-}; do wtype -s 150 $step; done
sleep 3.5; grim "$OUT/4-sent.png"
cp "$XDG_DATA_HOME/mluva-blood/history.sqlite3" "$OUT/" 2>/dev/null
"$APP" quit; kill "$agent" 2>/dev/null
for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$app" 2>/dev/null || exit 0; sleep 0.3; done
echo "still running three seconds after quit" >> "$OUT/app.log"
