"""An HTTP stand-in for the speech services that take a finished recording.

`fake_services.py '[{"status": 200, "body": "{}"}, …]' [CERTIFICATE_FOLDER [HOST]]` prints its
address, gives one answer to each connection and prints each request as one JSON line. An answer may
also have `headers`, `stall` (say nothing) or `cut` (promise more than is sent, then say nothing).
With a certificate folder it speaks TLS, with a certificate for `localhost` made there when missing.
"""

import json
import os
import pathlib
import socketserver
import ssl
import subprocess
import sys

ANSWERS = json.loads(sys.argv[1])
PARENT = os.getppid()


def read_request(stream) -> dict:
    method, path, _ = stream.readline().decode().split()
    headers = {}
    while line := stream.readline().decode().strip():
        name, _, value = line.partition(":")
        headers[name.lower()] = value.strip()
    body = stream.read(int(headers.get("content-length", 0)))
    seen = {"method": method, "path": path, "headers": headers, "parts": []}
    if "boundary=" in headers.get("content-type", ""):
        mark = b"--" + headers["content-type"].split("boundary=")[1].encode()
        assert body.endswith(b"\r\n" + mark + b"--\r\n")
        for part in body.split(mark)[1:-1]:
            head, _, value = part.removeprefix(b"\r\n").removesuffix(b"\r\n").partition(b"\r\n\r\n")
            name = head.decode().split('name="')[1].split('"')[0]
            is_file = b"filename=" in head
            seen["parts"].append([name, value.hex() if is_file else value.decode()])
    return seen


class Service(socketserver.StreamRequestHandler):
    def handle(self) -> None:
        print(json.dumps(read_request(self.rfile)), flush=True)
        answer = self.server.answers.pop(0)
        if answer.get("stall"):
            self.rfile.read(1)
            return
        body = answer.get("body", "").encode() + b" " * answer.get("padding", 0)
        length = len(body) + (1000 if answer.get("cut") else 0)
        lines = [f"HTTP/1.1 {answer.get('status', 200)} Answer", f"Content-Length: {length}", "Connection: close"]
        lines += [f"{name}: {value}" for name, value in answer.get("headers", {}).items()]
        self.wfile.write("\r\n".join(lines).encode() + b"\r\n\r\n" + body)
        if answer.get("cut"):
            self.rfile.read(1)


class Server(socketserver.TCPServer):
    answers = ANSWERS

    def service_actions(self) -> None:
        """A failed test does not stop its stand-in, so it goes with the test program."""
        if os.getppid() != PARENT:
            os._exit(0)

    def handle_error(self, request, client_address) -> None:
        """A client that hangs up is part of some tests."""


def certificate(folder: pathlib.Path) -> ssl.SSLContext:
    cert, key = folder / "cert.pem", folder / "key.pem"
    if not cert.exists():
        make = "openssl req -x509 -newkey rsa:2048 -nodes -subj /CN=localhost -addext subjectAltName=DNS:localhost -days 1"
        subprocess.run([*make.split(), "-out", cert, "-keyout", key], check=True, capture_output=True)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.load_cert_chain(cert, key)
    return context


with Server(("127.0.0.1", 0), Service) as server:
    scheme, host = "http", "127.0.0.1"
    if len(sys.argv) > 2:
        server.socket = certificate(pathlib.Path(sys.argv[2])).wrap_socket(server.socket, server_side=True)
        scheme, host = "https", sys.argv[3]
    print(f"{scheme}://{host}:{server.server_address[1]}", flush=True)
    server.serve_forever(poll_interval=0.05)
