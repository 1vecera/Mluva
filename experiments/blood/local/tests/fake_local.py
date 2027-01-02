#!/usr/bin/env python3
"""Stand-ins for the programs and the file server that `local` talks to.

server CONFIG ARGS…   llama.cpp's server, answering as the released fixtures of the Rust tests say
CONFIG MODEL FOLDER DEVICE   the worker program; the library's path is the configuration here
files FOLDER          a file server that prints its address
pack OUT KIND         writes a runtime archive
"""
import http.server, io, json, os, signal, sys, tarfile, time


def note(config, value):
    with open(config["trace"], "a") as out:
        out.write(json.dumps(value) + "\n")


def stream(answer):
    if "body_hex" in answer:
        return bytes.fromhex(answer["body_hex"])
    out = b""
    for event in answer["events"]:
        if isinstance(event, dict) and "raw" in event:
            out += event["raw"].encode()
        elif isinstance(event, dict) and "comment_size" in event:
            out += b":" + b"X" * (event["comment_size"] - 2) + b"\n"
        else:
            out += b"data: " + json.dumps(event, ensure_ascii=False).encode() + b"\n\n"
    return out if answer.get("done") is False else out + answer.get("done_text", "data: [DONE]\n").encode()


def server(config, arguments):
    if arguments == ["--list-devices"]:
        sys.stdout.write(config["devices"])
        return
    note(config, {"kind": "start", "pid": os.getpid(), "arguments": arguments, "environment": sorted(os.environ)})
    if config.get("ignore_term"):
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
    if config.get("exit_start"):
        return
    answers = iter(config["responses"])
    healths = iter(config.get("health", []))

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def reply(self, status, body):
            self.send_response(status)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):
            self.reply(next(healths, 200), b"{}")

        def do_POST(self):
            payload = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            allowed = self.headers["Authorization"] == "Bearer " + os.environ["LLAMA_API_KEY"]
            note(config, {"kind": "request", "allowed": allowed, "path": self.path, "payload": payload})
            answer = next(answers, config["responses"][-1])
            time.sleep(answer.get("wait", 0))
            self.reply(answer.get("status", 200), stream(answer))

    port = int(arguments[arguments.index("--port") + 1])
    http.server.HTTPServer(("127.0.0.1", port), Handler).serve_forever()


def worker(config, arguments):
    note(config, {"kind": "start", "pid": os.getpid(), "arguments": arguments, "environment": sorted(os.environ)})
    if config.get("exit_start"):
        return
    answers = iter(config["responses"])
    for line in sys.stdin:
        request = json.loads(line)
        with open(request["path"], "rb") as sound:
            size = len(sound.read())
        note(config, {"kind": "request", "language": request["language"], "size": size, "mode": os.stat(request["path"]).st_mode & 0o777})
        answer = next(answers, config["responses"][-1])
        time.sleep(answer.get("wait", 0))
        print(answer.get("raw") or json.dumps(answer["json"]), flush=True)


def files(folder):
    class Handler(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def do_GET(self):
            if self.path.startswith("/moved/"):
                self.send_response(302)
                self.send_header("Location", self.path[len("/moved"):])
                self.end_headers()
            elif self.path.startswith("/away/"):
                self.send_response(302)
                self.send_header("Location", "ftp://127.0.0.1/file")
                self.end_headers()
            else:
                super().do_GET()

    os.chdir(folder)
    listener = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    print(f"http://127.0.0.1:{listener.server_port}", flush=True)
    listener.serve_forever()


def pack(out, kind):
    with tarfile.open(out, "w:gz") as archive:
        def add(name, content=b"", mode=0o644, **more):
            member = tarfile.TarInfo(name)
            member.size, member.mode = len(content), mode
            for key, value in more.items():
                setattr(member, key, value)
            archive.addfile(member, io.BytesIO(content))

        add("llama-b11011/", type=tarfile.DIRTYPE, mode=0o755)
        add("llama-b11011/llama-server", b"\x7fELF program", 0o777)
        add("llama-b11011/lib.so.1", b"library")
        add("llama-b11011/lib.so", type=tarfile.SYMTYPE, linkname="lib.so.1")
        if kind == "escape":
            add("../outside", b"x")
        if kind == "link":
            add("llama-b11011/away", type=tarfile.SYMTYPE, linkname="/etc/passwd")


if sys.argv[1] == "server":
    server(json.load(open(sys.argv[2])), sys.argv[3:])
elif sys.argv[1] == "files":
    files(sys.argv[2])
elif sys.argv[1] == "pack":
    pack(*sys.argv[2:4])
else:
    worker(json.load(open(sys.argv[1])), sys.argv[2:])
