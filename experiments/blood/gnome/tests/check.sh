#!/bin/sh
# Plays the app's states to the GNOME extension in Node, with stand-ins for the Shell's modules and for `mluva-blood`.
# It checks what the old smoke test checks except how it looks: `check.sh`. A real Shell is needed for that.
set -eu
here=$(dirname "$(readlink -f "$0")"); t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
cp "$here"/../*.js "$here/stand-ins.mjs" "$here/check.mjs" "$t/"; echo '{"type":"module"}' > "$t/package.json"
cat > "$t/mluva-blood" <<'S'
#!/bin/sh
if [ "$1" != watch ]; then echo "$*" >> "${0%/*}/words"; exit 0; fi
[ "$2" = --overlay ] || exit 3
echo '{"phase":"idle","elapsed":0}'; while [ ! -e "${0%/*}/next" ]; do sleep 0.05; done
echo '{"phase":"preparing","detail":"Opening microphone","route":"ElevenLabs","delivery":"Paste armed"}'
echo '{"phase":"recording","elapsed":73,"level":0.5,"detail":"Listening","route":"ElevenLabs","preview":"the  words","delivery":"Copy only"}'; sleep 0.3
echo '{"phase":"processing","preview":"the words"}'; sleep 0.3
echo '{"phase":"copied","detail":"Copied."}'; sleep 0.3
echo '{"phase":"error","detail":"Dictation needs attention. Open Mluva."}'; sleep 0.3
echo 'not json'; sleep 0.3
echo '{"phase":"recording","elapsed":1}'; sleep 0.3
S
chmod +x "$t/mluva-blood"; sed -i "s|'mluva-blood'|'$t/mluva-blood'|" "$t/watcher.js"
node --no-warnings --import "data:text/javascript,import{register}from'node:module';register('file://$t/stand-ins.mjs')" "$t/check.mjs"
