"""A plain ws:// stand-in for a live speech service, with nothing but the standard library.

`fake_live.py SCRIPT` prints its address, plays the JSON script to one client and then prints one
JSON line: the request, every message it received and whether a ping was answered. Steps:
`{"send": TEXT}`, `{"binary": TEXT}`, `{"split": TEXT}` (in three pieces with a ping between them),
`{"until": END}` (reads until a message ends with END), `{"ping": true}` (and waits for the answer),
`{"close": true}`, `{"refuse": STATUS}` (instead of the handshake) and `{"cut": true}` (hangs up).
"""

import base64
import contextlib
import hashlib
import json
import os
import socket
import sys
import threading
import time

ACCEPT = b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
TEXT, BINARY, CLOSE, PING, PONG = 1, 2, 8, 9, 10


def frame(kind: int, body: bytes, end: bool = True) -> bytes:
    size = bytes([len(body)]) if len(body) < 126 else b"\x7e" + len(body).to_bytes(2, "big")
    return bytes([kind | (0x80 if end else 0)]) + size + body


class Client:
    def __init__(self, stream: socket.socket) -> None:
        self.stream, self.reader = stream, stream.makefile("rb")
        self.path = self.reader.readline().decode().split()[1]
        self.headers = {}
        while line := self.reader.readline().decode().strip():
            name, _, value = line.partition(":")
            self.headers[name.lower()] = value.strip()
        self.messages, self.pong, self.closed = [], False, False

    def accept(self) -> None:
        answer = base64.b64encode(hashlib.sha1(self.headers["sec-websocket-key"].encode() + ACCEPT).digest()).decode()
        self.write(f"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {answer}\r\n\r\n".encode())

    def write(self, data: bytes) -> None:
        self.stream.sendall(data)

    def message(self) -> bytes:
        """The next message; empty once the client has gone. Notes pongs on the way."""
        whole, kind = b"", 0
        while head := self.reader.read(2):
            size = head[1] & 0x7F
            if size > 125:
                size = int.from_bytes(self.reader.read(2 if size == 126 else 8), "big")
            mask = self.reader.read(4)
            body = bytes(b ^ mask[i % 4] for i, b in enumerate(self.reader.read(size)))
            opcode = head[0] & 0x0F
            if opcode == CLOSE:
                break
            if opcode == PONG:
                self.pong = True
                return b"pong"
            whole, kind = whole + body, opcode or kind
            if head[0] & 0x80:
                self.messages.append({"binary": kind == BINARY, "hex" if kind == BINARY else "text": whole.hex() if kind == BINARY else whole.decode()})
                return whole
        self.closed = True
        return b""

    def play(self, step: dict) -> None:
        match step:
            case {"send": text}:
                self.write(frame(TEXT, text.encode()))
            case {"binary": text}:
                self.write(frame(BINARY, text.encode()))
            case {"split": text}:
                data = text.encode()
                self.write(frame(TEXT, data[:9], False) + frame(PING, b"") + frame(0, data[9:20], False) + frame(0, data[20:]))
            case {"until": end}:
                while not self.closed and not self.message().endswith(end.encode()):
                    pass
            case {"ping": _}:
                self.write(frame(PING, b"alive"))
                while not self.closed and not self.pong:
                    self.message()
            case {"close": _}:
                self.write(frame(CLOSE, b"\x03\xe8"))


def leave_with(parent: int) -> None:
    """A failed test does not stop its stand-in, so it goes with the test program."""
    while os.getppid() == parent:
        time.sleep(0.05)
    os._exit(0)


threading.Thread(target=leave_with, args=[os.getppid()], daemon=True).start()
script = json.loads(sys.argv[1])
with socket.create_server(("127.0.0.1", 0)) as server:
    print(f"ws://127.0.0.1:{server.getsockname()[1]}/realtime", flush=True)
    client = Client(server.accept()[0])
    cut = False
    if script and "refuse" in script[0]:
        client.write(f"HTTP/1.1 {script[0]['refuse']} No\r\nContent-Length: 14\r\n\r\nprivate detail".encode())
    else:
        client.accept()
        for step in script:
            cut = cut or "cut" in step
            client.play(step)
        while not cut and client.message():
            pass
    with contextlib.suppress(OSError):
        client.stream.shutdown(socket.SHUT_RDWR)
    print(json.dumps({"path": client.path, "headers": client.headers, "messages": client.messages, "pong": client.pong}), flush=True)
