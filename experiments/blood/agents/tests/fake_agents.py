"""Stand-ins for the programs that answer at an agent's socket. Prints `ready`, then every message received.

    fake_agents.py herdr SOCKET ANSWERS        ANSWERS maps a method to its answers, the last one repeating.
    fake_agents.py claude FOLDER MODE          a Claude Code session with registry entry, inbox and transcript.
    fake_agents.py antigravity FOLDER ID       an Antigravity session that takes messages after 0.3 s.
"""

import fcntl
import json
import os
import pathlib
import signal
import socket
import sys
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


{"herdr": herdr, "claude": claude, "antigravity": antigravity}[sys.argv[1]](*sys.argv[2:])
