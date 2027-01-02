#!/bin/sh
# Every kind of session on one wheel, and a message for a Codex thread, inside the private desktop: SCENE=codex.sh stage.sh.
# The thread, the `codex` program, the Claude session and the other machine are stand-ins. Results in codex.txt.
here=$(dirname "$0"); fake="$XDG_RUNTIME_DIR"; conf="$XDG_CONFIG_HOME/mluva-blood"; agents="$(readlink -f "$here/../agents/tests/fake_agents.py")"
mkdir -p "$HOME/.claude" "$HOME/.codex" "$OUT/bin" "$fake/herdr-core"; mkdir -p -m 700 "$conf"
ln -s "$HOME/.claude" "$fake/claude"; ln -s . "$fake/runtime"
echo '{"welcome_completed": true}' >"$conf/config.json"; echo '{"enabled": true}' >"$conf/agent-voice.json"
printf '#!/bin/sh\necho started >>"%s/servers.txt"\nexec python3 "%s" codex-server "${3#unix://}" "$CODEX_HOME" >>"%s/asked.txt" 2>&1\n' "$OUT" "$agents" "$OUT" >"$OUT/bin/codex"
chmod +x "$OUT/bin/codex"; export PATH="$OUT/bin:$PATH"
python3 "$agents" claude "$fake" queues >"$OUT/agent.txt" 2>&1 & claude=$!
python3 "$agents" codex "$HOME/.codex" "${MODE:-idle}" >"$OUT/thread.txt" 2>&1 & thread=$!
python3 "$agents" herdr "$fake/herdr-core/default.sock" '{"server.status":[{"result":{"core":{"id":"fixture","name":"this-box"}}}],"terminal.list":[{"result":{"terminals":[
  {"address":"rohan/t7","state":"live","labels":{"where":"Fix build"},"created_ms":1200,"foreground":{"name":"codex","pid":70,"cwd":"/other"},"status":{"state":"blocked"}},
  {"address":"rohan/t8","state":"live","labels":{"where":"Synthetic notes"},"created_ms":1300,"foreground":{"name":"claude","pid":71,"cwd":"/other"},"status":{"state":"idle"}}]}}]}' >/dev/null 2>&1 & herdr=$!
dbus-monitor --session "interface='org.freedesktop.Notifications'" >"$OUT/notices.txt" 2>&1 & monitor=$!
say() { echo "$1: $2" >>"$OUT/codex.txt"; }
"$APP" >"$OUT/app.log" 2>&1 & app=$!; sleep 4
"$APP" agents list | jq -c '.recipients[] | [.display_name, .kind, .route, .delivery, .status]' >>"$OUT/codex.txt"
"$APP" agents select 01900000-0000-7000-8000-00000000a001 | jq -c '[.ok, .error]' >>"$OUT/codex.txt"
"$APP" agent; sleep 1; grim "$OUT/1-wheel.png"
"$APP" agent; sleep 1.5; "$APP" agent; sleep "${AFTER:-1.2}"; grim "$OUT/2-countdown.png"; sleep "${WAIT:-6}"; grim "$OUT/3-after.png"
say "messages put in the queue" "$(grep -c 'thread/queue/add' "$OUT/asked.txt")"
say "state" "$("$APP" agents status | jq -c '[.delivery, .selected.display_name, .connected]')"
# The session dies while it is chosen: the wheel opens, stays open and another session is taken.
kill "$thread"; sleep 2.5; "$APP" agent; sleep 1; "$APP" agent; sleep 0.8; grim "$OUT/4-gone.png"
wtype d; sleep 0.8; grim "$OUT/5-chosen.png"; "$APP" cancel
say "servers started" "$(wc -l <"$OUT/servers.txt")"
"$APP" quit; wait "$app"; sleep 0.3; say "servers left" "$(pgrep -f "codex-server $fake" | wc -l)"
kill "$claude" "$herdr" "$monitor" 2>/dev/null; grep 'string "' "$OUT/notices.txt" | grep -i 'sent to\|kept\|prompt' >>"$OUT/codex.txt"; :
