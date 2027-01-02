"""The paths tests/phone.py leaves out: sending at stop, a repeated and a failed upload, an end from the computer, and a
phone that is gone. It prints what the page is told."""
import base64, io, json, os, struct, subprocess, sys, time, urllib.error, urllib.request, wave

key, out = sys.argv[1:]
app = os.environ["APP"]
part = lambda raw: base64.urlsafe_b64encode(raw).rstrip(b"=")
claims = {"iss": "https://test.cloudflareaccess.com", "aud": ["app"], "exp": 4000000000, "nbf": 0, "type": "app"}
text = part(b'{"alg":"RS256","typ":"JWT","kid":"test-key"}') + b"." + part(json.dumps(claims).encode())
signed = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key, "-keyform", "DER"], input=text, capture_output=True, check=True).stdout
token = (text + b"." + part(signed)).decode()
name = lambda n: f"4c7f3f9e-1f0e-4b5e-9d8b-00000000000{n}"
sound = b"".join(struct.pack("<h", (i * 97) % 8000) for i in range(8000))


def ask(path, body=None, kind="application/json"):
    headers = {"Cf-Access-Jwt-Assertion": token, "Origin": "https://recorder.example", "Content-Type": kind}
    try:
        with urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:8797" + path, body, headers), timeout=10) as answer:
            return json.load(answer)
    except urllib.error.HTTPError as refused:
        return {"phase": refused.code, **json.load(refused)}


def done(path):
    for _ in range(300):
        answer = ask(path)
        if answer["phase"] not in ("processing", "recording"):
            break
        time.sleep(0.1)
    return answer


def speak(n, pieces):
    time.sleep(0.5)
    print("start", ask(f"/api/live/{name(n)}", b"")["phase"])
    for i in range(pieces):
        ask(f"/api/live/{name(n)}/chunks/{i}", sound, "application/octet-stream")
        time.sleep(0.4)


file = io.BytesIO()
with wave.open(file, "wb") as w:
    w.setnchannels(1), w.setsampwidth(2), w.setframerate(16000), w.writeframes(sound * 4)
inbox = f"/api/recordings/{name(1)}"
for turn in ("refused", "again", "repeated"):
    ask(inbox, file.getvalue(), "audio/wav")
    print("inbox", turn, done(inbox))
speak(2, 4)
subprocess.run(["grim", out + "/1-recording.png"])
print("second", ask(f"/api/live/{name(9)}", b""))
subprocess.run([app, "toggle"])
print("stopped here", done(f"/api/live/{name(2)}"))
speak(3, 4)
subprocess.run([app, "cancel"])
print("cancelled here", done(f"/api/live/{name(3)}"))
time.sleep(1)
speak(4, 3)
print("stop", ask(f"/api/live/{name(4)}/stop", b'{"sequence":3}')["phase"], done(f"/api/live/{name(4)}"))
speak(5, 2)
time.sleep(21)
print("gone", ask(f"/api/live/{name(5)}"))
print("list", [r["text"] for r in ask("/api/recordings")])
