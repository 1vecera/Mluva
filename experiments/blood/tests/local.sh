#!/bin/sh
# A dictation with the model on this computer, inside the private desktop: SCENE=local.sh stage.sh. The model is
# copied from the installed Mluva by the app itself, as in Settings.
conf="$XDG_CONFIG_HOME/mluva-blood"; data="$XDG_DATA_HOME"; mkdir -p -m 700 "$conf" "$data/mluva-blood" "$data/mluva"
cp -r --reflink=auto "$REAL_DATA/models" "$REAL_DATA/qwen-runtime" "$data/mluva-blood/"
echo '{"welcome_completed": true, "transcription_provider": "local", "local_device": "cuda", "microphone_target": null}' >"$conf/config.json"
"$APP" settings 2>/dev/null; "$APP" >"$OUT/app.log" 2>&1 & app=$!
sleep 3; "$APP" settings; sleep 1.5; grim "$OUT/1-settings.png"; "$APP" show
"$APP" toggle; sleep "$(awk "BEGIN{print $HOLD/1000}")"; "$APP" toggle; sleep 2; grim "$OUT/2-loading.png"
for _ in $(seq 60); do sleep 1; n=$(sqlite3 "$data/mluva-blood/history.sqlite3" 'select count(*) from transcription_history'); [ "$n" = 0 ] || break; done
sleep 1; grim "$OUT/3-words.png"; cp "$data/mluva-blood/history.sqlite3" "$OUT/"
pgrep -fa 'llama' | cut -c1-120 >"$OUT/model.txt"
"$APP" quit; wait "$app"; pgrep -f "$data/mluva-blood" >>"$OUT/left.txt"
rm -rf "$data/mluva-blood/models" "$data/mluva-blood/qwen-runtime"
