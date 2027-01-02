"""A stand-in for Mluva's account server, with nothing but the standard library.

It prints its address, then follows the rules of `hosted/server/service.mjs` that a device can see:
sign-in with PKCE, devices, tickets, notes with revisions, merges, deleted notes and the live
connection. `POST /control` with `{"do": ...}` acts as another device or breaks something.
"""

import base64
import hashlib
import json
import socket
import socketserver
import threading
import urllib.parse
import uuid
from http.server import BaseHTTPRequestHandler

ACCEPT = b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
OTHER = "aaaaaaaa-0000-4000-8000-000000000001"


def url64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


class Account:
    def __init__(self) -> None:
        self.lock = threading.RLock()
        self.challenge, self.renewals, self.offline = "", 0, False
        self.expires_in = 3600
        self.devices = {OTHER: {"id": OTHER, "name": "Phone", "kind": "phone", "online": True}}
        self.notes, self.deleted, self.refused, self.tickets = {}, set(), set(), set()
        self.requests, self.live, self.sockets, self.faults = [], [], [], {}

    def save(self, body: dict, new: bool) -> tuple[int, dict]:
        key, old = body["id"], self.notes.get(body["id"])
        if key in self.refused:
            return 413, {}
        if key in self.deleted:
            return 410, {}
        if old and old["operationId"] == body["operationId"]:
            return 200, old
        if new and old or not new and (not old or old["revision"] != body["baseRevision"]):
            return 409, {}
        for source in body.get("mergedSources", []):
            if source["id"] not in self.notes or self.notes[source["id"]]["revision"] != source["baseRevision"]:
                return 409, {}
        for source in body.get("mergedSources", []):
            del self.notes[source["id"]]
            self.deleted.add(source["id"])
        self.notes[key] = {**body, "revision": (old["revision"] if old else 0) + 1, "updatedAt": 5}
        return 200, self.notes[key]

    def push(self, event: dict) -> None:
        for one in self.sockets:
            one.send_text(json.dumps(event))

    def control(self, order: dict) -> dict:
        match order["do"]:
            case "log":
                return {"requests": self.requests, "live": self.live}
            case "notes":
                return {"notes": list(self.notes.values()), "devices": list(self.devices.values()), "renewals": self.renewals}
            case "add":
                note = {"title": "", "deliveredText": "", "mode": "dictation", "rewrites": [], "segments": [], "revision": 1, "createdAt": 1791800000000, "updatedAt": 5, "deviceId": OTHER, "operationId": str(uuid.uuid4())}
                self.notes[order["note"]["id"]] = {**note, **order["note"]}
            case "edit":
                note = self.notes[order["id"]]
                self.notes[order["id"]] = {**note, "text": order["text"], "revision": note["revision"] + 1, "operationId": str(uuid.uuid4())}
            case "delete":
                self.notes.pop(order["id"], None)
                self.deleted.add(order["id"])
                if order.get("tell"):
                    self.push({"type": "history.changed", "id": order["id"], "deleted": True})
            case "refuse":
                self.refused.add(order["id"])
            case "offline":
                self.offline = order["on"]
                if self.offline:
                    for one in self.sockets:
                        one.connection.shutdown(socket.SHUT_RDWR)
            case "expire":
                self.expires_in = order["seconds"]
            case "push":
                self.push(order["event"])
            case "fault":
                self.faults[order["path"]] = order["status"]
        return {}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    account: Account

    def log_message(self, *_: object) -> None: ...

    def answer(self, status: int, value: object) -> None:
        body = json.dumps(value).encode()
        self.send_response(status)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def page(self, status: int, html: str, to: str = "") -> None:
        self.send_response(status)
        self.send_header("Content-Type", "text/html")
        self.send_header("Content-Length", str(len(html)))
        if to:
            self.send_header("Location", to)
        self.end_headers()
        self.wfile.write(html.encode())

    def handle_any(self) -> None:
        a, (path, _, query) = self.account, self.path.partition("?")
        size = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(size).decode()
        if path == "/live":
            return self.serve_live(dict(urllib.parse.parse_qsl(query)).get("ticket", ""))
        with a.lock:
            if path == "/control":
                return self.answer(200, a.control(json.loads(raw)))
            if a.offline:
                self.close_connection = True
                return None
            if path == "/oauth2/authorize":
                # The sign-in page, for a real browser: a press on the button returns to the app as the service does.
                self.server.back = a.control({"do": "authorize", "url": self.path})["callback"]
                return self.page(200, "<title>Stand-in sign-in</title><body style='font:24px sans-serif;padding:60px'><a href='/go'>Sign in</a>")
            if path == "/go":
                return self.page(302, "", self.server.back)
            a.requests.append({"method": self.command, "path": path, "query": query, "body": raw})
            if path in a.faults:
                return self.answer(a.faults[path], {})
            status, value = self.route(path, dict(urllib.parse.parse_qsl(query)), raw)
            return self.answer(status, value)

    do_GET = do_POST = do_PUT = do_DELETE = handle_any

    def route(self, path: str, query: dict, raw: str) -> tuple[int, object]:
        a, origin = self.account, f"http://127.0.0.1:{self.server.server_address[1]}"
        if path == "/config.json":
            return 200, {"api": f"{origin}/api", "websocket": f"{origin.replace('http', 'ws')}/live", "login": origin, "clientId": "client", "origin": origin}
        if path == "/oauth2/token":
            form = dict(urllib.parse.parse_qsl(raw))
            if form["grant_type"] == "authorization_code":
                if form["code"] != "good code" or form["redirect_uri"] != "mluva://account" or url64(hashlib.sha256(form["code_verifier"].encode()).digest()) != a.challenge:
                    return 400, {}
            elif form["refresh_token"] != f"private-refresh-{a.renewals}":
                return 400, {}
            else:
                a.renewals += 1
            token = f"head.{url64(json.dumps({'sub': 'alice'}).encode())}.private-access-{a.renewals}"
            return 200, {"access_token": token, "refresh_token": f"private-refresh-{a.renewals}", "expires_in": a.expires_in}
        if path == "/oauth2/revoke":
            return 200, {}
        if not self.headers.get("Authorization", "").endswith(f".private-access-{a.renewals}") or self.headers.get("Origin") != origin:
            return 401, {}
        body = json.loads(raw) if raw else {}
        device = query.get("deviceId") or path.rsplit("/", 1)[1]
        if raw and body["deviceId"] != device:
            return 400, {}
        match self.command, path.removeprefix("/api").split("/")[1:]:
            case "POST", ["devices"]:
                a.devices[body["id"]] = {"id": body["id"], "name": body["name"], "kind": body["kind"], "online": True}
                return 200, {}
            case _ if device not in a.devices:
                return 403, {}
            case "GET", ["devices"]:
                return 200, {"devices": list(a.devices.values())}
            case "DELETE", ["devices", key]:
                a.devices.pop(key, None)
                return 200, {}
            case "POST", ["ticket"]:
                a.tickets.add(ticket := f"a+b/{uuid.uuid4()}")
                return 200, {"ticket": ticket}
            case "GET", ["history"]:
                # One note to a page, so that every page has to be asked for.
                keys, at = sorted(a.notes), query.get("cursor", "")
                left = [k for k in keys if f"+{k}" > at]
                return 200, {"entries": [a.notes[k] for k in left[:1]], "cursor": f"+{left[0]}" if len(left) > 1 else None}
            case "POST", ["history"]:
                return a.save(body, True)
            case "PUT", ["history", _]:
                return a.save(body, False)
            case "DELETE", ["history", key]:
                a.notes.pop(key, None)
                a.deleted.add(key)
                return 200, {}
            case "GET", ["history", key]:
                return (200, a.notes[key]) if key in a.notes else (410 if key in a.deleted else 404, {})
        return 404, {}

    def send_text(self, text: str) -> None:
        body = text.encode()
        size = bytes([len(body)]) if len(body) < 126 else b"\x7e" + len(body).to_bytes(2, "big")
        self.wfile.write(b"\x81" + size + body)

    def serve_live(self, ticket: str) -> None:
        a = self.account
        self.close_connection = True
        if a.offline or ticket not in a.tickets:
            return self.answer(401, {})
        a.tickets.discard(ticket)
        key = base64.b64encode(hashlib.sha1(self.headers["Sec-WebSocket-Key"].encode() + ACCEPT).digest()).decode()
        self.wfile.write(f"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: {key}\r\n\r\n".encode())
        a.sockets.append(self)
        try:
            while head := self.rfile.read(2):
                size = head[1] & 0x7F
                if size > 125:
                    size = int.from_bytes(self.rfile.read(2 if size == 126 else 8), "big")
                mask = self.rfile.read(4)
                text = bytes(b ^ mask[i % 4] for i, b in enumerate(self.rfile.read(size)))
                if head[0] & 0x0F == 8:
                    break
                message = json.loads(text)
                if message["action"] != "stream":
                    continue
                a.live.append(message)
                if a.faults.pop("ack", None):
                    # The confirmation is lost with the connection.
                    self.connection.shutdown(socket.SHUT_RDWR)
                    break
                self.send_text(json.dumps({"type": "ack", "sessionId": message["sessionId"], "sequence": message["sequence"]}))
        except (OSError, ValueError):
            pass
        finally:
            a.sockets.remove(self)


class Server(socketserver.ThreadingTCPServer):
    allow_reuse_address = daemon_threads = True

    def handle_error(self, *_: object) -> None:
        """A device that hangs up is no failure."""


# The sign-in page of a real server would keep the challenge; here the test hands it over.
def authorize(self: Account, order: dict) -> dict:
    query = dict(urllib.parse.parse_qsl(urllib.parse.urlsplit(order["url"]).query))
    assert query["response_type"] == "code" and query["code_challenge_method"] == "S256" and query["scope"] == "openid email"
    self.challenge = query["code_challenge"]
    return {"callback": "mluva://account?" + urllib.parse.urlencode({"code": "good code", "state": query["state"]})}


control = Account.control
Account.control = lambda self, order: authorize(self, order) if order["do"] == "authorize" else control(self, order)
Handler.account = Account()
with Server(("127.0.0.1", 0), Handler) as server:
    print(f"http://127.0.0.1:{server.server_address[1]}", flush=True)
    server.serve_forever()
