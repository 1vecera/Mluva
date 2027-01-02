#!/bin/sh
# The app ends in the middle of a recording: by Ctrl+C, by a closed terminal, by a kill. The next start offers the sound.
mkdir -p -m 700 "$XDG_CONFIG_HOME/mluva-blood"
echo '{"welcome_completed": true, "global_recording_key": "F8", "audio_retention_policy": "failures"}' >"$XDG_CONFIG_HOME/mluva-blood/config.json"
rows() { sqlite3 "$XDG_DATA_HOME/mluva-blood/history.sqlite3" "select delivery_outcome, length(raw_text), substr(created_at,1,16), retained_audio_path is not null from transcription_history"; }
for how in INT HUP KILL; do
  "$APP" background >>"$OUT/app.log" 2>&1 & app=$!
  sleep 2.5; "$APP" toggle; sleep 3
  for c in $(pgrep -P "$app"); do echo "child $(cat /proc/$c/comm): $(grep SigBlk /proc/$c/status)"; done
  kill -$how "$app"; n=0; while kill -0 "$app" 2>/dev/null && [ $n -lt 50 ]; do sleep 0.1; n=$((n+1)); done
  echo "$how: ended after $n tenths; rows: $(rows | tr '\n' ' '); files: $(ls "$XDG_DATA_HOME/mluva-blood/recordings" | wc -l); socket: $(ls "$XDG_RUNTIME_DIR" | grep -c mluva-blood.sock)"
done
"$APP" >>"$OUT/app.log" 2>&1 & app=$!
sleep 3; echo "after the next start: $(rows | tr '\n' ' ')"; grim "$OUT/1-notice.png"; "$APP" history; sleep 1.5; grim "$OUT/2-history.png"
ls -ld "$XDG_DATA_HOME/mluva-blood/recordings"; for f in "$XDG_DATA_HOME"/mluva-blood/recordings/*; do ffprobe -v error -show_entries format=duration -of csv=p=0 "$f"; done
"$APP" quit; sleep 2; kill -0 "$app" 2>/dev/null && echo "still running"
