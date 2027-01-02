#!/bin/sh
# Loads the bar button without a screen, against a stand-in for the app: `load.sh OUT`. It has its own home,
# runtime folder and PATH entries; nothing reaches the live bar. Pictures and the log land in OUT.
set -eu
here=$(dirname "$(readlink -f "$0")"); out=$1; shell=${OMARCHY_SHELL:-/usr/share/omarchy/shell}
command -v quickshell >/dev/null && [ -d "$shell/Ui" ] || { echo "Omarchy's shell is not installed." >&2; exit 3; }
rm -rf "$out"; mkdir -p "$out/home" "$out/bin" "$out/config"; out=$(readlink -f "$out")
run=$(mktemp -d); trap 'rm -rf "$run"' EXIT
unset DISPLAY WAYLAND_DISPLAY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS AT_SPI_BUS_ADDRESS
ln -s "$shell/Commons" "$shell/Ui" "$out/config/"; cp "$here/shell.qml" "$out/config/"; cp -r "$here/.." "$out/config/widget"
cat > "$out/bin/mluva-blood" <<'S'
#!/bin/sh
# Plays the states of a recording, two turns of the test for the first and one for the others.
if [ "$1" != watch ]; then echo "$*" >> "$OUT/words"; exit 0; fi
echo '{"phase":"stopped","elapsed":0}'; sleep 1.75
echo '{"phase":"idle","elapsed":0}'; sleep 0.7
echo '{"phase":"recording","elapsed":65}'; sleep 0.7
echo '{"phase":"processing","elapsed":0}'; sleep 0.7
echo '{"phase":"error","elapsed":0}'; sleep 0.7
echo 'not json'; sleep 9
S
printf '#!/bin/sh\necho "uwsm-app $*" >> "$OUT/words"\n' > "$out/bin/uwsm-app"
chmod +x "$out/bin/"*
env -i PATH="$out/bin:/usr/bin:/bin" HOME="$out/home" XDG_RUNTIME_DIR="$run" OUT="$out" LC_ALL=C.UTF-8 QT_QPA_PLATFORM=offscreen \
  QT_QUICK_BACKEND=software DBUS_SESSION_BUS_ADDRESS="unix:path=$run/none" DBUS_SYSTEM_BUS_ADDRESS="unix:path=$run/none" \
  timeout 30 quickshell -p "$out/config" > "$out/log" 2>&1 || { tail -20 "$out/log" >&2; exit 1; }
grep -o "SEEN.*" "$out/log" > "$out/seen" || { tail -20 "$out/log" >&2; exit 1; }
cat > "$out/wanted" <<'W'
SEEN stopped 0 false Mluva off
SEEN stopped 0 true Mluva off
SEEN idle 0 false Mluva
SEEN recording 65 false Recording · 65 seconds · Stop dictation
SEEN processing 0 false Transcribing
SEEN error 0 false Mluva error
SEEN stopped 0 false Mluva off
W
diff "$out/wanted" "$out/seen"
printf 'uwsm-app -- cz.mluva.Blood.desktop:background\nrecord\ncancel\nquit\n' | diff - "$out/words"
! grep -E "widget/.*(Error|not defined|Unable)" "$out/log"
echo "The bar button loads, follows the app and speaks its words."
