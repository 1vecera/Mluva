#!/bin/sh
# Runs a script on a private, invisible desktop: `private.sh OUT SCRIPT [ARG…]`. The script gets its own home folder
# and session bus, `$APP` (the program) and `$OUT` (for pictures with grim). Nothing reaches the real desktop.
# One desktop runs at a time over all copies of this folder. Everything in it lives in a scope of its own, which ends
# with this script, when it is broken off, and after `$LIMIT` seconds at the latest.
set -eu
here=$(dirname "$(readlink -f "$0")")/..
out=$1; shift; rm -rf "$out"; mkdir -p "$out/home/.local/state/omarchy/current/theme"; out=$(readlink -f "$out")
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/mluva-blood-desktop.lock"; flock 9
run=$(mktemp -d) # short, because a socket path has little room
scope=mluvablood-desktop-$$.scope real=$XDG_RUNTIME_DIR
finish() { trap - EXIT; XDG_RUNTIME_DIR=$real systemctl --user stop "$scope" 2>/dev/null || :
  for m in gvfs doc; do fusermount3 -qu "$run/$m" 2>/dev/null || :; done; rm -rf "$run"; }
trap finish EXIT; trap 'exit 130' INT TERM HUP
theme="$HOME/.local/state/omarchy/current/theme/colors.toml"
[ "${THEME:-}" = none ] || cp "${THEME:-$theme}" "$out/home/.local/state/omarchy/current/theme/colors.toml" 2>/dev/null || :
cat > "$out/sway.conf" <<C
output HEADLESS-1 resolution ${SIZE:-1280x800} bg #3b4252 solid_color
default_border none
floating_modifier none
for_window [title="^Mluva Blood$"] floating enable, move position center
bindsym --no-repeat Mod4+F8 exec \$APP press
bindsym --no-repeat --release Mod4+F8 exec \$APP release
exec sh -c '"\$0" "\$@" >"\$OUT/script.log" 2>&1; swaymsg exit' $*
C
unset DISPLAY WAYLAND_DISPLAY SWAYSOCK HYPRLAND_INSTANCE_SIGNATURE DBUS_SESSION_BUS_ADDRESS AT_SPI_BUS_ADDRESS
# The running agents, their servers and every real key stay out of reach as well.
for name in $(env | grep -oE "^((HC_|HERDR|CLAUDE|CODEX|ANTIGRAVITY|DAS_|OP_)[A-Za-z0-9_]*|[A-Za-z0-9_]*(KEY|TOKEN|SECRET|PASSWORD|CREDENTIAL)[A-Za-z0-9_]*)="); do
  name=${name%=}; [ "$(printenv "$name")" = stand-in-key ] || unset "$name"
done
systemd-run --user --scope --quiet --collect --slice=mluvablood.slice --unit="$scope" -p RuntimeMaxSec=$((${LIMIT:-90} + 5)) -p TimeoutStopSec=3 env \
  APP="${APP:-$here/build/mluva-blood}" OUT="$out" PATH="$here/tests:$PATH" HOME="$out/home" XDG_RUNTIME_DIR="$run" \
  XDG_CONFIG_HOME="$out/home/.config" XDG_CACHE_HOME="$out/home/.cache" XDG_DATA_HOME="$out/home/.local/share" XDG_STATE_HOME="$out/home/.local/state" \
  WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 ATSPI_DBUS_IMPLEMENTATION=dbus-daemon GTK_A11Y=none GIO_USE_VFS=local GSK_RENDERER=cairo \
  timeout -k 3 "${LIMIT:-90}" dbus-run-session -- ${SWAY:-sway} -c "$out/sway.conf" >"$out/sway.log" 2>&1 9>&- & 
wait $! || : # so that a signal ends the desktop at once
