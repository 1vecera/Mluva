#!/bin/sh
# The account page against the stand-in server, with stand-ins for the keyring and the browser.
t=$(readlink -f "$(dirname "$0")/..")
mkdir -p "$OUT/bin"
printf '#!/bin/sh\nexec sh %s/account/tests/keyring.sh %s "$@"\n' "$t" "$OUT" >"$OUT/bin/secret-tool"
cat >"$OUT/bin/xdg-open" <<X
#!/bin/sh
back=\$(python3 -c 'import json,sys,urllib.request as u; print(json.load(u.urlopen(u.Request(sys.argv[1]+"/control", json.dumps({"do":"authorize","url":sys.argv[2]}).encode())))["callback"])' "\$MLUVA_ACCOUNT_ORIGIN" "\$1")
(sleep 1; "$APP" "\$back") >/dev/null 2>&1 &
X
chmod +x "$OUT/bin/"*; export PATH="$OUT/bin:$PATH"
python3 "$t/account/tests/fake_account.py" >"$OUT/server.log" & server=$!
sleep 0.5; export MLUVA_ACCOUNT_ORIGIN="$(head -1 "$OUT/server.log")"
( sleep 11
ctl() { curl -s -d "$1" "$MLUVA_ACCOUNT_ORIGIN/control" >/dev/null; }
ctl '{"do":"add","note":{"id":"11111111-1111-4111-8111-111111111111","title":"Plan for Tuesday","rawText":"Remote original","text":"Written on the phone"}}'
ctl '{"do":"push","event":{"type":"history.changed","id":"x"}}'
ctl '{"do":"push","event":{"type":"stream","sessionId":"x","sequence":0,"phase":"partial","text":"Ahoj z telefonu","deviceName":"Phone"}}' ) &
sh "$t/tests/window.sh"
kill "$server"
