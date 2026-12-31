#!/bin/sh
# Speech through a server of one's own, and a missing key, on the private desktop: SCENE=server.sh stage.sh. Results in server.txt.
conf="$XDG_CONFIG_HOME/mluva-blood"; mkdir -p -m 700 "$conf"
python3 - "$OUT/requests.txt" <<'P' & server=$!
import http.server, json, sys
n = 0
class Answer(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        global n
        body = self.rfile.read(int(self.headers["Content-Length"]))
        n += 1
        with open(sys.argv[1], "a") as f: print(self.path, len(body), file=f)
        text = json.dumps({"text": f"Whole of {len(body) // 32000} seconds." if len(body) > 130000 else f"Part {n}."}).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(text))); self.end_headers()
        self.wfile.write(text)
    def log_message(self, *a): pass
http.server.HTTPServer(("127.0.0.1", 18099), Answer).serve_forever()
P
cat >"$conf/config.json" <<'J'
{"welcome_completed": true, "transcription_provider": "litellm", "transcription_base_url": "http://127.0.0.1:18099", "transcription_remote_model": "whisper-1", "transcription_chunk_seconds": 3}
J
"$APP" >"$OUT/app.log" 2>&1 & app=$!; sleep 3
"$APP" toggle; sleep 7.5; grim "$OUT/1-parts.png"; "$APP" toggle; sleep 2; grim "$OUT/2-whole.png"
echo "own server: $(wl-paste)" >"$OUT/server.txt"; "$APP" quit; wait "$app"
echo '{"welcome_completed": true}' >"$conf/config.json"; for name in $(env | grep -o "^[A-Z_]*ELEVEN[A-Z_]*"); do unset "$name"; done
"$APP" >>"$OUT/app.log" 2>&1 & app=$!; sleep 3
"$APP" toggle; sleep 1; pgrep -P "$app" python3 >/dev/null && echo "the microphone is open without a key" >>"$OUT/server.txt"
grim "$OUT/3-no-key.png"; "$APP" quit; kill "$server"
