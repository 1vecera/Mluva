#!/bin/sh
# More of the phone's recorder than phone.sh: `FIXTURES=… LIMIT=120 private.sh OUT tests/phone_more.sh`. The service for
# dictation is another one than Scribe, which the inbox has to use all the same.
here=$(dirname "$(readlink -f "$0")"); fixtures=${FIXTURES:?the folder with signing-key.der and keys.json}
conf="$XDG_CONFIG_HOME/mluva-blood"; mkdir -p -m 700 "$conf"
echo '{"welcome_completed": true, "microphone_target": null, "transcription_provider": "mistral"}' >"$conf/config.json"
echo '{"enabled": true, "origin": "https://recorder.example", "team": "https://test.cloudflareaccess.com", "audience": "app"}' >"$conf/phone.json"
mkdir "$OUT/bin"; printf '#!/bin/sh\ncat "%s"\n' "$fixtures/keys.json" >"$OUT/bin/curl"; chmod +x "$OUT/bin/curl"; export PATH="$OUT/bin:$PATH"
python3 "$here/phone_service.py" >"$OUT/service.log" & service=$!
sleep 0.7; export ELEVENLABS_API_KEY=synthetic-key MISTRAL_API_KEY=synthetic-key MLUVA_BLOOD_ENDPOINT="$(head -1 "$OUT/service.log")"
"$APP" >"$OUT/app.log" 2>&1 & app=$!
sleep 3; "$APP" watch >"$OUT/watch.txt" & watch=$!
python3 "$here/phone_more.py" "$fixtures/signing-key.der" "$OUT" >"$OUT/phone.txt" 2>&1
sleep 1; grim "$OUT/2-end.png"
sqlite3 "$XDG_DATA_HOME/mluva-blood/history.sqlite3" 'select application_identifier, delivery_outcome, recognition_route, raw_text, delivered_text from transcription_history' >"$OUT/history.txt"
"$APP" quit; wait "$app"; kill "$watch" "$service"
