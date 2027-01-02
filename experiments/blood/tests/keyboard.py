"""A keyboard for the private desktop with the codes of a real one: reads `tap ctrl+alt+Escape`, `down F8`, `up F8`, `wait SECONDS`.

`wtype` invents its own key codes, which a nested Hyprland reads with its own layout. Speaks the Wayland wire format directly.
"""
import os, socket, struct, subprocess, sys, tempfile, time

CODES = {"Escape": 1, "Shift": 42, "Ctrl": 29, "Alt": 56, "Super": 125, "F11": 87, "F12": 88, "Return": 28, "Space": 57, "a": 30, "v": 47}
CODES |= {f"F{n}": 58 + n for n in range(1, 11)}
MASKS = {"shift": ("Shift", 1), "ctrl": ("Ctrl", 4), "alt": ("Alt", 8), "super": ("Super", 64)}
wire = socket.socket(socket.AF_UNIX)
wire.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ.get("OUTER") or os.environ["WAYLAND_DISPLAY"]))


def send(target: int, opcode: int, body: bytes = b"", fds: list[int] | None = None) -> None:
    socket.send_fds(wire, [struct.pack("=IHH", target, opcode, 8 + len(body)) + body], fds or [])


def text(value: str) -> bytes:
    raw = value.encode() + b"\0"
    return struct.pack("=I", len(raw)) + raw + b"\0" * (-len(raw) % 4)


def globals_until_done() -> dict[str, int]:
    found, data = {}, b""
    while True:
        data += wire.recv(65536)
        while len(data) >= 8 and len(data) >= (size := struct.unpack("=IHH", data[:8])[2]):
            target, opcode, _ = struct.unpack("=IHH", data[:8])
            body, data = data[8:size], data[size:]
            if target == 2 and opcode == 0:
                name, length = struct.unpack("=II", body[:8])
                found[body[8 : 7 + length].decode()] = name
            if target == 3:
                return found


def key(name: str, pressed: int) -> None:
    send(6, 1, struct.pack("=III", int(time.monotonic() * 1000) & 0xFFFFFFFF, CODES[name], pressed))
    time.sleep(0.03)


def hold(names: list[str], pressed: int) -> None:
    mask = 0
    for name in names:
        mask |= MASKS[name][1]
        key(MASKS[name][0], pressed)
    if names:
        send(6, 2, struct.pack("=IIII", mask if pressed else 0, 0, 0, 0))
        time.sleep(0.03)


send(1, 1, struct.pack("=I", 2))  # wl_display.get_registry -> 2
send(1, 0, struct.pack("=I", 3))  # wl_display.sync -> 3
there = globals_until_done()
for new, kind in ((4, "wl_seat"), (5, "zwp_virtual_keyboard_manager_v1")):
    send(2, 0, struct.pack("=I", there[kind]) + text(kind) + struct.pack("=II", 1, new))
send(5, 0, struct.pack("=II", 4, 6))  # create_virtual_keyboard(seat) -> 6
keymap = subprocess.run(["xkbcli", "compile-keymap", "--layout", "us"], capture_output=True, check=True).stdout + b"\0"
with tempfile.TemporaryFile() as file:
    file.write(keymap)
    file.flush()
    send(6, 0, struct.pack("=II", 1, len(keymap)), [file.fileno()])
time.sleep(0.3)
for line in sys.stdin:
    verb, _, what = line.strip().partition(" ")
    *mods, name = what.split("+")
    match verb:
        case "wait":
            time.sleep(float(what))
        case "down":
            hold(mods, 1)
            key(name, 1)
        case "up":
            key(name, 0)
            hold(mods, 0)
        case "tap":
            hold(mods, 1)
            key(name, 1)
            time.sleep(0.05)
            key(name, 0)
            hold(mods, 0)
