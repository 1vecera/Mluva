#!/bin/sh
# A dictation to an agent from the command line, inside the private desktop: SCENE=agents.sh stage.sh. The agent is a stand-in with
# a registry entry and an inbox of its own; what it received ends up in agent.txt.
here=$(dirname "$0"); fake="$XDG_RUNTIME_DIR"; mkdir -p "$HOME/.claude" "$XDG_CONFIG_HOME/mluva-blood"
ln -s "$HOME/.claude" "$fake/claude"; ln -s . "$fake/runtime"
chmod 700 "$XDG_CONFIG_HOME/mluva-blood"
echo '{"welcome_completed": true}' >"$XDG_CONFIG_HOME/mluva-blood/config.json"
python3 "$here/../agents/tests/fake_agents.py" claude "$fake" "${MODE:-queues}" >"$OUT/agent.txt" 2>&1 & agent=$!
do_() { echo "== $*"; "$APP" agents "$@"; echo "exit $?"; }
{ do_ status; } >"$OUT/commands.txt"
"$APP" >"$OUT/app.log" 2>&1 & app=$!
sleep 3
{ do_ list; do_ record; do_ select nobody
  id=$("$APP" agents list | jq -r '.recipients[0].session'); do_ select "$id"; do_ status; do_ record; } >>"$OUT/commands.txt"
sleep "$(awk "BEGIN{print $HOLD/1000}")"
{ do_ status; do_ record; sleep 6; do_ status; do_ clear; } >>"$OUT/commands.txt"
"$APP" quit; wait "$app"; kill "$agent" 2>/dev/null; :
