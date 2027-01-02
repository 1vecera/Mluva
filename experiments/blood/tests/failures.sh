#!/bin/sh
# What a person reads when a speech service refuses, is slow, breaks off or hears nothing, and devices that come and go,
# on the private desktop: `private.sh OUT tests/failures.sh`. Results in failures.txt and pictures.
mkfifo "$OUT/pointer"; python3 "$(dirname "$0")/pointer.py" <"$OUT/pointer" & exec 9>"$OUT/pointer"
export MLUVA_TEST_PCM="$OUT/tone.pcm"; python3 -c 'import math,struct,sys; open(sys.argv[1],"wb").write(b"".join(struct.pack("<h",int(6000*math.sin(i*0.15))) for i in range(96000)))' "$MLUVA_TEST_PCM"
conf="$XDG_CONFIG_HOME/mluva-blood"; mkdir -p -m 700 "$conf"; mkdir "$OUT/bin"; export PATH="$OUT/bin:$PATH"
cat >"$OUT/bin/pw-dump" <<'D'
#!/bin/sh
cat "$OUT/devices.json"
D
chmod +x "$OUT/bin/pw-dump"
devices() { python3 - "$@" >"$OUT/devices.json" <<'P'
import json, sys
print(json.dumps([{"id": 40 + i, "type": "PipeWire:Interface:Node", "info": {"props": {"media.class": kind, "node.name": name.lower().replace(" ", "-"), "node.description": name}}}
    for i, (kind, name) in enumerate(a.split("=") for a in sys.argv[1:])]))
P
}
python3 - <<'P' & server=$!
import http.server, json, time
class Answer(http.server.BaseHTTPRequestHandler):
    def do_POST(self):
        code = int(self.path.split("/")[1]); self.rfile.read(int(self.headers["Content-Length"]))
        text = b'{"text": ""}' if code == 204 else b'{"error": "inner words"}'
        self.send_response(200 if code in (204, 299) else code); self.send_header("Content-Length", str(len(text) + (500 if code == 299 else 0))); self.end_headers()
        self.wfile.write(text)
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", 18212), Answer).serve_forever()
P
devices "Audio/Source=Desk microphone" "Audio/Sink=Speakers"
wtype -s 120000 & typist=$!
for case in 401 404 429 503 204 299 none; do
  address="http://127.0.0.1:18212/$case"; [ "$case" != none ] || address="http://127.0.0.1:1"
  echo '{"welcome_completed": true, "transcription_provider": "litellm", "transcription_base_url": "'"$address"'"}' >"$conf/config.json"
  "$APP" >"$OUT/app.log" 2>&1 & app=$!; sleep 2.5
  "$APP" toggle; sleep 1.5; "$APP" toggle; [ "$case" = 429 ] && sleep 4; [ "$case" = 503 ] && sleep 4; sleep 1.5; grim -g "115,738 1050x47" "$OUT/$case.png"
  "$APP" quit; wait "$app"
done
"$APP" >"$OUT/app.log" 2>&1 & app=$!; sleep 2.5
"$APP" commands; sleep 0.4; wtype "microphone input"; sleep 0.3; wtype -k Return; sleep 0.8; echo "click 500 290" >&9; sleep 0.6; grim "$OUT/devices-1.png"
devices "Audio/Source=Headset" "Audio/Sink=Speakers"
"$APP" commands; sleep 0.4; wtype "refresh devices"; sleep 0.3; wtype -k Return; sleep 0.8; grim "$OUT/devices-2.png"; echo "click 950 197" >&9; sleep 1; grim "$OUT/devices-3.png"
"$APP" quit; wait "$app"; grep -o '"microphone_target[^,]*' "$conf/config.json" >"$OUT/failures.txt"; kill "$server" "$typist"
