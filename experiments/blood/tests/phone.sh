#!/bin/sh
# A phone records into the running app: `private.sh OUT tests/phone.sh`. The keys of the sign-in are synthetic, and
# a stand-in for `curl` hands them out. With LIVE=1 the service gives words while the phone records.
here=$(dirname "$(readlink -f "$0")"); fixtures=${FIXTURES:?the folder with signing-key.der and keys.json}
conf="$XDG_CONFIG_HOME/mluva-blood"; mkdir -p -m 700 "$conf"
echo '{"welcome_completed": true, "microphone_target": null}' >"$conf/config.json"
echo '{"enabled": true, "origin": "https://recorder.example", "team": "https://test.cloudflareaccess.com", "audience": "app"}' >"$conf/phone.json"
mkdir "$OUT/bin"; printf '#!/bin/sh\ncat "%s"\n' "$fixtures/keys.json" >"$OUT/bin/curl"; chmod +x "$OUT/bin/curl"; export PATH="$OUT/bin:$PATH"
if [ -n "${LIVE:-}" ]; then uv run "$here/talker.py" >"$OUT/service.log" 2>&1 & service=$!; while ! grep -q -m1 '^ws://' "$OUT/service.log"; do sleep 0.2; done
else python3 "$here/../speech/tests/fake_services.py" '[{"status": 200, "body": "{\"text\": \"Bring the keys on Thursday.\", \"language_code\": \"eng\"}"}]' >"$OUT/service.log" & service=$!; fi
sleep 0.5; export ELEVENLABS_API_KEY=synthetic-key MLUVA_BLOOD_ENDPOINT="$(grep -m1 -E '^(ws|http)://' "$OUT/service.log")"
"$APP" >"$OUT/app.log" 2>&1 & app=$!
sleep 3
"$APP" watch >"$OUT/watch.txt" & watch=$!
python3 "$here/phone.py" "$fixtures/signing-key.der" "$OUT" >"$OUT/phone.txt" 2>&1
sleep 1; grim "$OUT/2-words.png"; wl-paste >"$OUT/clipboard.txt" 2>/dev/null; "$APP" settings; sleep 1
(sleep 0.5; echo click 163 115; sleep 1; echo move 600 500; echo wheel 3; sleep 1) | python3 "$here/pointer.py"; sleep 0.5; grim "$OUT/3-settings.png"
curl() { :; }; ss -ltnp >"$OUT/ports.txt" 2>&1; ls -la "$XDG_RUNTIME_DIR" >>"$OUT/ports.txt"
sqlite3 "$XDG_DATA_HOME/mluva-blood/history.sqlite3" 'select application_identifier, delivery_outcome, recognition_route, raw_text from transcription_history' >"$OUT/history.txt"
"$APP" quit; wait "$app"; sleep 0.6; kill "$watch" "$service"
