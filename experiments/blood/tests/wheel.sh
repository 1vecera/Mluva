#!/bin/sh
# The keys while the wheel of sessions or a countdown is there, inside the private desktop: SCENE=wheel.sh stage.sh. The desktop
# catches the keys first, so they arrive as commands. Results in wheel.txt.
here=$(dirname "$0"); fake="$XDG_RUNTIME_DIR"; conf="$XDG_CONFIG_HOME/mluva-blood"; mkdir -p "$HOME/.claude"; mkdir -p -m 700 "$conf"
ln -s "$HOME/.claude" "$fake/claude"; ln -s . "$fake/runtime"
echo '{"welcome_completed": true}' >"$conf/config.json"; echo '{"enabled": true}' >"$conf/agent-voice.json"
python3 "$here/../agents/tests/fake_agents.py" claude "$fake" queues >"$OUT/agent.txt" 2>&1 & agent=$!
"$APP" >"$OUT/app.log" 2>&1 & app=$!; sleep 3
layers() { swaymsg -rt get_outputs | jq -c '[.[].layer_shell_surfaces[]? | .namespace]'; }
phase() { "$APP" watch & w=$!; sleep 0.4; kill $w; }
say() { echo "$1: $2" >>"$OUT/wheel.txt"; }
"$APP" agent; sleep 0.8; grim "$OUT/1-wheel.png"; "$APP" cancel; sleep 0.6; grim "$OUT/2-cancelled.png"
say "cancel closes the wheel" "$(phase | head -1)"
"$APP" agent; sleep 0.8; "$APP" press; sleep 1.5; grim "$OUT/3-transcript.png"
say "the recording key records without the agent" "$(phase | head -1)"
"$APP" press; sleep 3; say "sent to the agent after it" "$(grep -c '"type":"user"' "$OUT/agent.txt")"
"$APP" agent; sleep 0.8; "$APP" agent; sleep 1.5; "$APP" agent; sleep 1; grim "$OUT/4-countdown.png"; "$APP" cancel; sleep 3
say "sent after a cancelled countdown" "$(grep -c '"type":"user"' "$OUT/agent.txt")"; grim "$OUT/5-kept.png"
"$APP" quit; wait "$app"; kill "$agent"
