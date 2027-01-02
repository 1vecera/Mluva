#!/bin/sh
# Runs a script on a real Hyprland of its own, as a window of the private Sway: `private.sh OUT sh tests/hypr.sh SCRIPT [ARG…]`.
# It sees neither input devices nor screens, no seat and no system bus, so it cannot reach the real screen or keyboard.
# Sway has to be started with `shell7.c` preloaded, as `HYPR=1 stage.sh` does.
cat > "$OUT/hyprland.lua" <<C
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = ${SCALE:-1} })
hl.config({ general = { gaps_out = 0, border_size = 0 }, animations = { enabled = false }, misc = { disable_hyprland_logo = true, disable_splash_rendering = true, disable_watchdog_warning = true }, ecosystem = { no_update_news = true, no_donation_nag = true } })
C
hidden=; for d in /dev/dri/card*; do hidden="$hidden --ro-bind /dev/null $d"; done
env LIBSEAT_BACKEND=none DBUS_SYSTEM_BUS_ADDRESS=unix:path=/nonexistent HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_VARS=1 \
  HYPRLAND_NO_SD_TARGET=1 HYPRLAND_NO_CRASHREPORTER=1 bwrap --die-with-parent --dev-bind / / --tmpfs /dev/input $hidden Hyprland --config "$OUT/hyprland.lua" >"$OUT/hyprland.log" 2>&1 & there=$!
for _ in $(seq 50); do
  sleep 0.2
  for d in "$XDG_RUNTIME_DIR"/hypr/*/; do [ -S "$d/.socket.sock" ] && [ -s "$d/hyprland.lock" ] && lock=$d/hyprland.lock; done
  [ -n "${lock:-}" ] && break
done
[ -n "${lock:-}" ] || { echo "Hyprland did not start"; cat "$XDG_RUNTIME_DIR"/hypr/*/hyprland.log; exit 1; }
# Keys from `keyboard.py` come through Sway, as if a keyboard were plugged in.
export OUTER="$WAYLAND_DISPLAY"
HYPRLAND_INSTANCE_SIGNATURE=$(basename "$(dirname "$lock")"); WAYLAND_DISPLAY=$(sed -n 2p "$lock"); export HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY
unset SWAYSOCK DISPLAY
trap 'kill "$there"' EXIT
sleep 1; "$@"
