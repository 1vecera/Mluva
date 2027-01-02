"""Stand-ins for the programs that answer at an agent's socket. Prints `ready`, then every message received.

    fake_agents.py herdr SOCKET ANSWERS        ANSWERS maps a method to its answers, the last one repeating.
    fake_agents.py claude FOLDER MODE          a Claude Code session with registry entry, inbox and transcript.
    fake_agents.py antigravity FOLDER ID       an Antigravity session that takes messages after 0.3 s.
    fake_agents.py codex HOME MODE             a Codex thread that holds its lock, and a helper's lock beside it. MODE is
                                               how it treats its queue, or `daemon MODE` when the daemon runs the thread.
    fake_agents.py codex-server SOCKET HOME    what `codex app-server` answers; the queue is a file under HOME.
"""

import base64
import fcntl
import hashlib
import json
import os
import pathlib
import signal
import socket
import struct
import sys
import threading
import time

signal.alarm(60)


def say(text):
    print(text, flush=True)


def listen(path):
    server = socket.socket(socket.AF_UNIX)
    server.bind(str(path))
    os.chmod(path, 0o600)
    server.listen(8)
    return server


def read_line(client):
    data = b""
    while not data.endswith(b"\n"):
        block = client.recv(65536)
        if not block:
            break
        data += block
    return data


def herdr(path, answers):
    answers = json.loads(answers)
    server = listen(path)
    say("ready")
    while True:
        client, _ = server.accept()
        with client:
            line = read_line(client)
            if not line:
                continue
            question = json.loads(line)
            say(line.decode().strip())
            known = answers.get(question["method"], [{"error": {"code": -32601, "message": "unknown method"}}])
            answer = known.pop(0) if len(known) > 1 else known[0]
            if answer == "hang up":
                continue
            filled = json.dumps({"id": question["id"], **answer}).replace("$OPERATION", str(question["params"].get("operation_id")))
            client.sendall(filled.encode() + b"\n")


def claude(folder, mode):
    pid = os.getpid()
    started = pathlib.Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[19]
    root = pathlib.Path(folder)
    inbox = (root / "runtime").resolve() / "cc-socks"
    sessions = root / "claude" / "sessions"
    project = root / "claude" / "projects" / "-synthetic-project"
    for path in (inbox, sessions, project):
        path.mkdir(mode=0o700, parents=True)
    server = listen(inbox / f"{pid}.sock")
    transcript = project / "session-a.jsonl"
    old = {"type": "queue-operation", "operation": "enqueue", "content": "spusť testy", "sessionId": "session-a"}
    transcript.write_text(json.dumps(old) + "\n" + json.dumps({"type": "ai-title", "aiTitle": "Synthetic notes"}) + "\n")
    entry = {
        "pid": pid, "procStart": started, "sessionId": "session-a", "kind": "interactive", "cwd": "/synthetic/project",
        "startedAt": 5, "status": "idle", "name": "notes-3f", "peerProtocol": 1, "messagingSocketPath": str(inbox / f"{pid}.sock"),
    }
    (sessions / f"{pid}.json").write_text(json.dumps(entry))
    say(f"ready {pid} {started}")

    def record(value):
        with transcript.open("a") as out:
            out.write(json.dumps(value, ensure_ascii=False) + "\n")

    while True:
        client, _ = server.accept()
        with client:
            line = read_line(client)
        if not line:
            continue
        say(line.decode().strip())
        message = json.loads(line)
        text = message["message"]["content"]
        if mode == "queues":
            record({"type": "queue-operation", "operation": "enqueue", "content": text, "sessionId": "session-a"})
            time.sleep(0.3)
            record({"type": "user", "uuid": message["uuid"], "message": {"role": "user", "content": text}})
        if mode == "holds":
            record({"type": "system", "content": f"Held peer message from mluva: «{text[:6]}…» approve it"})


def antigravity(folder, session):
    root = pathlib.Path(folder)
    (root / "presence").mkdir(parents=True)
    messages = root / "brain" / session / ".system_generated" / "messages"
    messages.mkdir(parents=True)
    lock = open(root / "presence" / f"{session}.lock", "w")
    fcntl.flock(lock, fcntl.LOCK_EX)
    say(f"ready {os.getpid()}")
    while True:
        for notice in (messages / "undelivered").glob("*"):
            time.sleep(0.3)
            notice.unlink()
            say((messages / f"{notice.name}.json").read_text())
        time.sleep(0.05)


THREAD = "01900000-0000-7000-8000-00000000a001"
HELPER = "01900000-0000-7000-8000-00000000b002"


class Store:
    """The queue and the turns that every Codex server of one home shares, in a file."""

    def __init__(self, home):
        self.path = pathlib.Path(home) / "synthetic-store.json"
        self.lock = open(f"{self.path}.lock", "a")

    def change(self, body):
        fcntl.flock(self.lock, fcntl.LOCK_EX)
        try:
            state = json.loads(self.path.read_text()) if self.path.exists() else {"queue": [], "turns": [], "mode": "idle", "count": 0}
            result = body(state)
            self.path.write_text(json.dumps(state))
            return result
        finally:
            fcntl.flock(self.lock, fcntl.LOCK_UN)


def dispatch(state):
    """The thread takes its oldest queued message into a turn."""
    if state["queue"]:
        item = state["queue"].pop(0)
        typed = {"type": "userMessage", "clientId": "00000000-0000-4000-8000-0000000000aa", "content": []}
        state["turns"].insert(0, {"items": [typed, {"type": "userMessage", "clientId": item["clientUserMessageId"], "content": item["input"]}]})


def codex_answer(store, loaded, method, params):
    def add(state):
        state["count"] += 1
        item = {"id": f"item-{state['count']}", "input": params["input"], "clientUserMessageId": params["clientUserMessageId"]}
        state["queue"].append(item)
        return item

    def delete(state):
        if state["mode"] == "taken":
            dispatch(state)
        before = len(state["queue"])
        state["queue"] = [item for item in state["queue"] if item["id"] != params["queuedSubmissionId"]]
        return len(state["queue"]) < before

    mode = store.change(lambda state: state["mode"])
    if method == "initialize":
        return {"result": {"userAgent": "synthetic"}}
    if method == "thread/loaded/list":
        return {"result": {"data": [THREAD] if loaded else []}}
    if method.startswith("thread/queue/") and mode == "old":
        return {"error": {"code": -32601, "message": "requires experimentalApi capability"}}
    if method == "thread/queue/list":
        return {"result": {"data": store.change(lambda state: state["queue"])}}
    if method == "thread/queue/add":
        return {"result": {"queuedSubmission": store.change(add)}}
    if method == "thread/queue/delete":
        return {"result": {"deleted": store.change(delete)}}
    if method == "thread/turns/list":
        return {"result": {"data": store.change(lambda state: state["turns"])}}
    if method == "thread/read":
        person = {
            "id": THREAD, "name": "Fix the build", "ephemeral": False, "threadSource": "user", "parentThreadId": None,
            "cwd": "/synthetic/project", "status": {"type": "active", "activeFlags": ["waitingOnApproval"]} if mode == "asks" else {"type": "idle"},
        }
        helper = {"id": HELPER, "name": None, "ephemeral": True, "threadSource": "thread_title", "status": {"type": "idle"}}
        return {"result": {"thread": person if params["threadId"] == THREAD else helper}}
    return {"error": {"code": -32600, "message": "not served here"}}


def frame(client, text, kind=1):
    data = text.encode()
    size = struct.pack("!B", len(data)) if len(data) < 126 else struct.pack("!BH", 126, len(data))
    client.sendall(bytes([0x80 | kind]) + size + data)


def exact(client, count):
    data = b""
    while len(data) < count:
        block = client.recv(count - len(data))
        if not block:
            raise ConnectionError
        data += block
    return data


def codex_talk(client, store, loaded):
    head = b""
    while not head.endswith(b"\r\n\r\n"):
        head += exact(client, 1)
    key = next(line.split(b": ")[1] for line in head.split(b"\r\n") if line.lower().startswith(b"sec-websocket-key"))
    accept = base64.b64encode(hashlib.sha1(key + b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest()).decode()
    client.sendall(f"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {accept}\r\n\r\n".encode())
    while True:
        first, size = exact(client, 2)
        size &= 0x7F
        if size >= 126:
            size = int.from_bytes(exact(client, 2 if size == 126 else 8), "big")
        mask = exact(client, 4)
        text = bytes(byte ^ mask[i % 4] for i, byte in enumerate(exact(client, size))).decode()
        if first & 0x0F != 1:
            continue
        question = json.loads(text)
        say(text)
        if "id" not in question:
            continue
        if question["method"] == "thread/queue/add":
            # What the server says and asks on its own comes first; the request must never be answered.
            frame(client, "", kind=9)
            frame(client, json.dumps({"method": "thread/queue/changed", "params": {}}))
            frame(client, json.dumps({"id": 0, "method": "item/commandExecution/requestApproval", "params": {}}))
        answer = codex_answer(store, loaded, question["method"], question["params"])
        if question["method"] == "thread/queue/add" and store.change(lambda state: state["mode"]) == "lost":
            client.close()
            return
        frame(client, json.dumps({"id": question["id"], **answer}))


def codex_server(path, home, loaded=False):
    server = listen(path)
    store = Store(home)

    def serve(client):
        try:
            codex_talk(client, store, loaded)
        except OSError:
            client.close()

    while True:
        client, _ = server.accept()
        threading.Thread(target=serve, args=(client,), daemon=True).start()


def codex(home, mode, inner=""):
    root = pathlib.Path(home)
    locks = root / "thread-writer-locks"
    locks.mkdir(mode=0o700, parents=True)
    held = []
    for name in (THREAD, HELPER):
        held.append(open(locks / f"{name}.lock", "w"))
        fcntl.flock(held[-1], fcntl.LOCK_EX)
    (locks / "01900000-0000-7000-8000-00000000c003.lock").write_text("")
    pid = os.getpid()
    store = Store(home)
    store.change(lambda state: state.update(mode=inner or mode))
    if mode == "daemon":
        started = int(pathlib.Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[19])
        boot = pathlib.Path("/proc/sys/kernel/random/boot_id").read_text().strip()
        (root / "app-server-daemon").mkdir(mode=0o700)
        (root / "app-server-control").mkdir(mode=0o700)
        (root / "app-server-daemon" / "daemon.pid").write_text(json.dumps({"pid": pid, "processIdentity": {"bootId": boot, "startTicks": started}}))
        threading.Thread(target=codex_server, args=(root / "app-server-control" / "app-server-control.sock", home, True), daemon=True).start()
        time.sleep(0.2)
    say(f"ready {pid}")
    while True:
        time.sleep(0.15)
        if store.change(lambda state: state["mode"]) in ("idle", "lost"):
            store.change(dispatch)


{"herdr": herdr, "claude": claude, "antigravity": antigravity, "codex": codex, "codex-server": codex_server}[sys.argv[1]](*sys.argv[2:])
