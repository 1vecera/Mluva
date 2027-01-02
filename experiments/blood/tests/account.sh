#!/bin/sh
# The account page against the stand-in server, with stand-ins for the keyring and the browser. REAL=1 signs in with a
# real Chromium, NONE=1 on a computer without one, where `%back` types the address the sign-in returned to.
t=$(readlink -f "$(dirname "$0")/..")
mkdir -p "$OUT/bin"
printf '#!/bin/sh\nexec sh %s/account/tests/keyring.sh %s "$@"\n' "$t" "$OUT" >"$OUT/bin/secret-tool"
if [ -n "${REAL:-}" ]; then
  # A real Chromium with the profile the app gives it, inside $OUT. It finds no other computer than this one.
  cat >"$OUT/bin/google-chrome-stable" <<X
#!/bin/sh
printf '%s\n' "\$@" >"$OUT/browser-args"; echo \$\$ >"$OUT/browser-pid"
exec /usr/bin/chromium --host-resolver-rules='MAP * ~NOTFOUND, EXCLUDE 127.0.0.1' --disable-background-networking --disable-component-update "\$@"
X
elif [ -n "${NONE:-}" ]; then
  # No browser of that family: the person's own one opens, and the address it returns to goes astray.
  mkdir "$OUT/few"; for p in /usr/bin/*; do case ${p##*/} in google-chrome*|chromium*|brave*|vivaldi*|microsoft-edge*|xdg-open) ;; *) ln -s "$p" "$OUT/few/" ;; esac; done
  cat >"$OUT/bin/xdg-open" <<X
#!/bin/sh
url=\$1
back=\$(python3 -c 'import json,sys,urllib.request as u; print(json.load(u.urlopen(u.Request(sys.argv[1]+"/control", json.dumps({"do":"authorize","url":sys.argv[2]}).encode())))["callback"])' "\$MLUVA_ACCOUNT_ORIGIN" "\$url")
printf %s "\$back" >"$OUT/back"
X
  PATH="$OUT/few"
else
  # It signs in by itself and opens the address with the first xdg-open on its path, as Chromium does.
  cat >"$OUT/bin/google-chrome-stable" <<X
#!/bin/sh
for word; do case \$word in --app=*) url=\${word#--app=} ;; esac; done
back=\$(python3 -c 'import json,sys,urllib.request as u; print(json.load(u.urlopen(u.Request(sys.argv[1]+"/control", json.dumps({"do":"authorize","url":sys.argv[2]}).encode())))["callback"])' "\$MLUVA_ACCOUNT_ORIGIN" "\$url")
sleep 2; xdg-open "\$back"; sleep 60
X
fi
chmod +x "$OUT/bin/"* 2>/dev/null; export PATH="$OUT/bin:$PATH"
python3 "$t/account/tests/fake_account.py" >"$OUT/server.log" & server=$!
sleep 0.5; export MLUVA_ACCOUNT_ORIGIN="$(head -1 "$OUT/server.log")"
[ -z "${REAL:-}" ] || (sleep 7; swaymsg '[title="^Mluva Blood$"] move position 900 0'; sleep 1; for p in $(pgrep -f -- "$OUT/home"); do ss -Htunp | grep "pid=$p,"; done >"$OUT/sockets.txt") &
( sleep 11
ctl() { curl -s -d "$1" "$MLUVA_ACCOUNT_ORIGIN/control" >/dev/null; }
ctl '{"do":"add","note":{"id":"11111111-1111-4111-8111-111111111111","title":"Plan for Tuesday","rawText":"Remote original","text":"Written on the phone"}}'
ctl '{"do":"push","event":{"type":"history.changed","id":"x"}}'
ctl '{"do":"push","event":{"type":"stream","sessionId":"x","sequence":0,"phase":"partial","text":"Ahoj z telefonu","deviceName":"Phone"}}' ) &
sh "$t/tests/window.sh"
kill "$server"
# Nothing of the sign-in window may be left.
ls "$XDG_DATA_HOME/mluva-blood" >"$OUT/left.txt"; pgrep -fa -- "--user-data-dir=$OUT" >>"$OUT/left.txt" || :
