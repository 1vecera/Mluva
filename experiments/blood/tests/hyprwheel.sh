#!/bin/sh
# The wheel of sessions on a real Hyprland with a real keyboard: SCENE=hyprwheel.sh HYPR=1 stage.sh.
here=$(dirname "$0"); fake="$XDG_RUNTIME_DIR"; conf="$XDG_CONFIG_HOME/mluva-blood"; mkdir -p "$HOME/.claude"; mkdir -p -m 700 "$conf"
ln -s "$HOME/.claude" "$fake/claude"; ln -s . "$fake/runtime"
echo '{"welcome_completed": true, "global_recording_key": "F8"}' >"$conf/config.json"; echo '{"enabled": true}' >"$conf/agent-voice.json"
python3 "$here/../agents/tests/fake_agents.py" claude "$fake" queues >"$OUT/agent.txt" 2>&1 & agent=$!
mkfifo "$OUT/keys"; python3 "$here/keyboard.py" <"$OUT/keys" & exec 3>"$OUT/keys"
python3 "$here/field.py" "$OUT/field.txt" >"$OUT/field.log" 2>&1 &
"$APP" background >"$OUT/app.log" 2>&1 & app=$!; sleep 3
key=$(hyprctl binds -j | jq -r '.[]|select(.description|test("choose an agent")).key'); echo "the agent key: $key"
state() { echo "$1: $(timeout 0.5 "$APP" watch | head -1)"; }
front() { hyprctl layers -j | jq -c '[.. | .namespace? // empty]'; }
echo "tap $key" >&3; sleep 1; echo "wheel: $(front)"; grim "$OUT/1-wheel.png"; echo tap Escape >&3; sleep 0.8; echo "after Escape: $(front)"
echo "tap $key" >&3; sleep 1; echo "tap $key" >&3; sleep 2; state "after choosing"; grim "$OUT/2-recording.png"
echo "tap $key" >&3; sleep 1.2; grim "$OUT/3-countdown.png"; sleep 5; echo "sent: $(grep -c '"type":"user"' "$OUT/agent.txt")"; grim "$OUT/4-sent.png"
"$APP" quit; sleep 1.5; kill -0 "$app" 2>/dev/null && echo "still running"; kill "$agent"
