"""A phone's browser for tests/phone.sh: signs in, records two seconds, stops and waits for its text."""
import base64, json, math, struct, subprocess, sys, time, urllib.request

key, out = sys.argv[1:]
part = lambda raw: base64.urlsafe_b64encode(raw).rstrip(b"=")
claims = {"iss": "https://test.cloudflareaccess.com", "aud": ["app"], "exp": 4000000000, "nbf": 0, "type": "app"}
text = part(b'{"alg":"RS256","typ":"JWT","kid":"test-key"}') + b"." + part(json.dumps(claims).encode())
signed = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key, "-keyform", "DER"], input=text, capture_output=True, check=True).stdout
token = (text + b"." + part(signed)).decode()
live = "/api/live/4c7f3f9e-1f0e-4b5e-9d8b-0f3f1f6f7a10"


def ask(path: str, body: bytes | None = None, kind: str = "application/json"):
    headers = {"Cf-Access-Jwt-Assertion": token, "Origin": "https://recorder.example", "Content-Type": kind}
    with urllib.request.urlopen(urllib.request.Request("http://127.0.0.1:8797" + path, body, headers), timeout=10) as answer:
        return json.load(answer)


print(ask(live, b""))
for i in range(8):
    tone = b"".join(struct.pack("<h", int(9000 * math.sin((i * 4000 + n) / 9))) for n in range(4000))
    ask(f"{live}/chunks/{i}", tone, "application/octet-stream")
    if i == 5:
        subprocess.run(["grim", out + "/1-recording.png"])
        print("so far:", ask(live)["text"])
    time.sleep(0.25)
print(ask(live + "/stop", b'{"sequence":8}'))
for _ in range(60):
    answer = ask(live)
    if answer["phase"] != "processing":
        break
    time.sleep(0.1)
print(answer)
print(ask("/api/recordings"))
