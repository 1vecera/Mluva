#!/bin/sh
# A recording that a sudden end left behind is in History at the next start, and Retry gets its words: HYPR=1
# SCENE=rescue.sh stage.sh. $STEPS has the clicks. SOUND is raw 16 kHz mono PCM.
T=$(dirname "$(readlink -f "$0")"); data="$XDG_DATA_HOME/mluva-blood"
mkdir -p -m 700 "$XDG_CONFIG_HOME/mluva-blood" "$data" "$data/recordings"; echo '{"welcome_completed": true}' >"$XDG_CONFIG_HOME/mluva-blood/config.json"
python3 - "$MLUVA_TEST_PCM" "$data/recordings/2027-01-02T154435.035697444Z.wav" <<'P'
import struct, sys
pcm = open(sys.argv[1], "rb").read()[:32000 * 6]
# The sizes are still those of the moment the recording began.
open(sys.argv[2], "wb").write(b"RIFF" + struct.pack("<I", 36) + b"WAVEfmt " + struct.pack("<IHHIIHH", 16, 1, 1, 16000, 32000, 2, 16) + b"data" + struct.pack("<I", 0) + pcm)
P
touch -d '1 hour ago' "$data/recordings/"*.wav
python3 "$T/../speech/tests/fake_services.py" '[{"status": 200, "body": "{\"text\": \"Bring the keys on Thursday.\", \"language_code\": \"eng\"}"}]' >"$OUT/service.log" & service=$!
sleep 0.5; export MLUVA_BLOOD_ENDPOINT="$(grep -m1 -E '^(ws|http)://' "$OUT/service.log")"
mkfifo "$OUT/p"; WAYLAND_DISPLAY=$OUTER python3 "$T/pointer.py" <"$OUT/p" & exec 9>"$OUT/p"; sleep 0.5
rows() { sqlite3 -readonly "$data/history.sqlite3" "select created_at, raw_text, delivery_outcome, retained_audio_path is not null from transcription_history" | sed "s/^/  $1: /"; }
"$APP" >"$OUT/app.log" 2>&1 & sleep 3; rows "after the start"; grim "$OUT/0-start.png"; "$APP" history; sleep 1.5
for step in ${STEPS:-=1}; do
  case $step in
    =*) sleep 0.5; grim "$OUT/${step#=}.png" ;;
    @*) echo "click $(echo "${step#@}" | tr , ' ')" >&9; sleep 0.5 ;;
    :*) rows "${step#:}" ;;
  esac
done
"$APP" quit; sleep 1; kill "$service"; cat "$OUT/app.log"; ls -la "$data/recordings"
