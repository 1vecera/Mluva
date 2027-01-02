#!/bin/sh
# Every kind of setting changed by hand on the private desktop, then read back from the file, from the request that a
# dictation sends, and after a restart: `private.sh OUT tests/settings.sh`. Results in settings.txt.
export MLUVA_TEST_PCM="$OUT/tone.pcm"; python3 -c 'import math,struct,sys; open(sys.argv[1],"wb").write(b"".join(struct.pack("<h",int(6000*math.sin(i*0.15))) for i in range(96000)))' "$MLUVA_TEST_PCM"
mkfifo "$OUT/pointer"; python3 "$(dirname "$0")/pointer.py" <"$OUT/pointer" & exec 9>"$OUT/pointer"
conf="$XDG_CONFIG_HOME/mluva-blood"; mkdir -p -m 700 "$conf"
say() { echo "$1: $2" >>"$OUT/settings.txt"; }
saved() { python3 -c 'import json,sys; c=json.load(open(sys.argv[1])); print(*[c.get(k) for k in sys.argv[2:]])' "$conf/config.json" "$@"; }
find() { "$APP" commands; sleep 0.4; wtype "$1"; sleep 0.3; wtype -k Return; sleep 0.8; }
click() { echo "click $1 $2" >&9; sleep 0.4; }
shot() { sleep 0.3; grim "$OUT/$1.png"; }
python3 - "$OUT/requests.txt" <<'P' & server=$!
import http.server, json, re, sys
class Answer(http.server.BaseHTTPRequestHandler):
    def reply(self, what):
        text = json.dumps(what).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(text))); self.end_headers()
        self.wfile.write(text)
    def note(self, text):
        with open(sys.argv[1], "a") as f: print(text, file=f)
    def do_GET(self):
        self.note("GET " + self.path)
        self.reply({"data": [{"id": "whisper-large", "mode": "audio_transcription"}, {"id": "chat", "mode": "chat"}, {"id": "parakeet"}]})
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        fields = re.findall(rb'name="(model|language)"\r\n\r\n([^\r]*)', body)
        self.note(f"POST {self.path} {len(body) // 32000} s " + " ".join(f"{k.decode()}={v.decode()}" for k, v in fields))
        self.reply({"text": "New line works comma yes."})
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", 18211), Answer).serve_forever()
P
field() { find "$1"; click 850 197; wtype -M ctrl a -m ctrl; wtype "$2"; sleep 1.2; }
find_files() { ls "$XDG_DATA_HOME/mluva-blood/recordings" 2>/dev/null | wc -l; }
start() { "$APP" >>"$OUT/app.log" 2>&1 & app=$!; sleep 2.5; }
dictate() { "$APP" toggle; sleep 4; "$APP" toggle; sleep 2; }
echo '{"welcome_completed": true}' >"$conf/config.json"; wtype -s 120000 & typist=$!
start
find litellm; click 327 455
field "api base url" "http://127.0.0.1:18211"
find "model id deployment"; click 955 260; sleep 1; shot 1-models; click 500 292; shot 2-chosen
find "transcription language"; click 900 197; click 465 253; wtype czech; sleep 0.3; shot 3-language; click 451 335
find "global recording key"; click 967 210; shot 4-key; click 700 292; sleep 0.4
find "spoken structure"; click 975 195
find "time format 12-hour"; find "widget position: lower left"
find "keep audio retention"; click 961 499; click 815 547; shot 5-privacy
find "dictionary replacement"; click 465 252; wtype yes; click 815 252; wtype Yep; click 942 297; sleep 0.5; shot 6-words
find "snippets trigger"; click 404 268; wtype sig; click 568 315; wtype One; wtype -k Return; wtype Two; click 929 315; sleep 0.5; shot 7-snippet
saved transcription_provider transcription_base_url transcription_remote_model language_code global_recording_key spoken_commands_enabled time_format widget_position audio_retention_policy history_retention_days >>"$OUT/settings.txt"
dictate; say clipboard "$(wl-paste)"; shot 8-result
"$APP" quit; wait "$app"
start; find "model id deployment"; shot 9-restart
find "dictionary replacement"; shot 10-restart
find "incognito"; click 977 439; sleep 0.5; shot 11-incognito
n() { sqlite3 "$XDG_DATA_HOME/mluva-blood/history.sqlite3" 'select count(*) from transcription_history'; }
say "rows before Incognito, kept recordings" "$(n) $(find_files)"; dictate; say "rows after, kept recordings" "$(n) $(find_files)"
# A folder in the file's place takes no change.
mv "$conf/config.json" "$OUT/config.json"; mkdir -p "$conf/config.json/full"
find "time format 24-hour"; find "incognito"; shot 12-not-saved; click 977 439; sleep 0.5; shot 13-session
"$APP" quit; wait "$app"; kill "$server" "$typist"
