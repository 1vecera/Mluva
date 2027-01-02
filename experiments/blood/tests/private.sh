#!/bin/sh
# Runs a script on a private, invisible desktop: `private.sh OUT SCRIPT [ARG…]`. The script gets its own home folder
# and session bus, `$APP` (the program) and `$OUT` (for pictures with grim). Nothing reaches the real desktop.
set -eu
here=$(dirname "$(readlink -f "$0")")/..
out=$1; shift; rm -rf "$out"; mkdir -p "$out/home/.local/state/omarchy/current/theme"; out=$(readlink -f "$out")
run=$(mktemp -d) # short, because a socket path has little room
trap 'for m in gvfs doc; do fusermount3 -qu "$run/$m" 2>/dev/null || :; done; rm -rf "$run"' EXIT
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
# The running agents and their servers stay out of reach as well.
for name in $(env | grep -oE "^(HC_|HERDR|CLAUDE|CODEX|ANTIGRAVITY)[A-Z_]*"); do unset "$name"; done
APP="${APP:-$here/build/mluva-blood}" OUT="$out" PATH="$here/tests:$PATH" HOME="$out/home" XDG_RUNTIME_DIR="$run" \
  XDG_CONFIG_HOME="$out/home/.config" XDG_CACHE_HOME="$out/home/.cache" XDG_DATA_HOME="$out/home/.local/share" XDG_STATE_HOME="$out/home/.local/state" \
  WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 ATSPI_DBUS_IMPLEMENTATION=dbus-daemon GTK_A11Y=none GIO_USE_VFS=local GSK_RENDERER=cairo \
  timeout "${LIMIT:-90}" dbus-run-session -- ${SWAY:-sway} -c "$out/sway.conf" >"$out/sway.log" 2>&1 || :
