"""A mouse for the private desktop: reads `click X Y`, `move X Y`, `down`, `up` and `wheel N` lines and moves a virtual pointer.

Speaks the Wayland wire format directly, because a headless compositor has no pointer of its own.
"""
import os, socket, struct, sys, time

LEFT = 0x110
width, height = map(int, os.environ.get("SIZE", "1280x800").split("x"))
wire = socket.socket(socket.AF_UNIX)
wire.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"]))


def send(target: int, opcode: int, body: bytes = b"") -> None:
    wire.sendall(struct.pack("=IHH", target, opcode, 8 + len(body)) + body)


def text(value: str) -> bytes:
    raw = value.encode() + b"\0"
    return struct.pack("=I", len(raw)) + raw + b"\0" * (-len(raw) % 4)


def globals_until_done() -> dict[str, int]:
    found, data = {}, b""
    while True:
        data += wire.recv(65536)
        while len(data) >= 8:
            target, opcode, size = struct.unpack("=IHH", data[:8])
            if len(data) < size:
                break
            body, data = data[8:size], data[size:]
            if target == 2 and opcode == 0:
                name, length = struct.unpack("=II", body[:8])
                found[body[8 : 7 + length].decode()] = name
            if target == 3:
                return found


def now() -> int:
    return int(time.monotonic() * 1000) & 0xFFFFFFFF


def motion(x: float, y: float) -> None:
    send(5, 1, struct.pack("=IIIII", now(), int(x), int(y), width, height))
    send(5, 4)


def button(pressed: int) -> None:
    send(5, 2, struct.pack("=III", now(), LEFT, pressed))
    send(5, 4)


send(1, 1, struct.pack("=I", 2))  # wl_display.get_registry -> 2
send(1, 0, struct.pack("=I", 3))  # wl_display.sync -> 3
name = globals_until_done()["zwlr_virtual_pointer_manager_v1"]
send(2, 0, struct.pack("=I", name) + text("zwlr_virtual_pointer_manager_v1") + struct.pack("=II", 1, 4))
send(4, 0, struct.pack("=II", 0, 5))  # create_virtual_pointer(no seat) -> 5
for line in sys.stdin:
    match line.split():
        case ["move", x, y]:
            motion(float(x), float(y))
        case ["click", x, y]:
            motion(float(x), float(y))
            time.sleep(0.08)
            button(1)
            time.sleep(0.05)
            button(0)
        case ["down"]:
            button(1)
        case ["up"]:
            button(0)
        case ["wheel", steps]:
            send(5, 3, struct.pack("=IIi", now(), 0, int(float(steps) * 15 * 256)))
            send(5, 4)
