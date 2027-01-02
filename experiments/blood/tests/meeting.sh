#!/bin/sh
# A meeting from start to export, inside the private desktop: `private.sh OUT tests/meeting.sh`, steered by $STEPS as in window.sh.
# The service first refuses, then answers with two speakers.
here=$(dirname "$(readlink -f "$0")")
python3 -c "
import math, os, struct
open(os.environ['OUT'] + '/tone.pcm', 'wb').write(b''.join(struct.pack('<h', int(4000 * math.sin(i / 9))) for i in range(160000)))"
python3 "$here/../speech/tests/fake_services.py" "$(cat "$here/meeting.json")" >"$OUT/service.log" & service=$!
sleep 0.5
export MLUVA_TEST_PCM="$OUT/tone.pcm" ELEVENLABS_API_KEY=synthetic-key MLUVA_BLOOD_ENDPOINT="$(head -1 "$OUT/service.log")"
sh "$here/window.sh"
kill "$service"
find "$XDG_DATA_HOME/mluva-blood/meetings" "$XDG_DATA_HOME/mluva-blood/exports" -printf '%M %s %P\n' >"$OUT/files.txt"
