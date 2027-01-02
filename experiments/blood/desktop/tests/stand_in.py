"""A stand-in desktop: a message bus of its own with a portal and one program that has a text field.

It starts a private `dbus-daemon` without any services, prints the bus address, then answers each line
of its input with one line. Nothing here can reach the real session.
"""

import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile

import dbus
import dbus.lowlevel
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib

PORTAL = "org.freedesktop.portal.Desktop"
PORTAL_PATH = "/org/freedesktop/portal/desktop"
KEYS = "org.freedesktop.portal.GlobalShortcuts"
REQUEST = "org.freedesktop.portal.Request"
SESSION = "org.freedesktop.portal.Session"
REGISTRY = "org.a11y.atspi.Registry"
EVENTS = "org.a11y.atspi.Event.Object"
ROOT = "/org/a11y/atspi/accessible/root"
CONFIG = """<busconfig><type>session</type><listen>unix:path=%s</listen><auth>EXTERNAL</auth>
<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>"""


class Portal:
    """Answers as the scenario of the released fixture says, and notes every call."""

    def __init__(self, bus: dbus.bus.BusConnection, scenario: str) -> None:
        self.bus, self.scenario = bus, scenario
        self.trace: list[dict] = []
        self.clients: list[str] = []
        self.sessions: list[str] = []
        self.requests: list[str] = []
        self.held = None
        self.binds = 0

    def signal(self, path: str, interface: str, member: str, signature: str, *body) -> None:
        message = dbus.lowlevel.SignalMessage(path, interface, member)
        message.append(*body, signature=signature)
        self.bus.send_message(message)

    def respond(self, request: str, code: int, results: dict) -> None:
        self.signal(request, REQUEST, "Response", "ua{sv}", code, results)

    def call(self, message) -> None:
        caller, member = message.get_sender(), message.get_member()
        if caller not in self.clients:
            self.clients.append(caller)
        client = self.clients.index(caller) + 1
        args = message.get_args_list()
        note = {"method": member, "client": client}
        self.trace.append(note)
        if member == "Register":
            note.update(body=str(args[0]), signature=f"({message.get_signature()})")
            if self.scenario == "registry-error":
                self.refuse(message, "org.freedesktop.DBus.Error.UnknownMethod")
            else:
                self.answer(message)
            return
        if member == "Close":
            session = message.get_interface() == SESSION
            owned = message.get_path() in (self.sessions if session else self.requests)
            note.update(kind="session" if session else "request", owned=owned)
            self.answer(message)
            return
        token = str(args[-1]["handle_token"])
        name = caller.lstrip(":").replace(".", "_")
        handle = f"{PORTAL_PATH}/request/{name}/{token}"
        if self.scenario == "alternate-early":
            handle += "_alternate"
        self.requests.append(handle)
        results: dict = {}
        note["signature"] = f"({message.get_signature()})"
        if member == "CreateSession":
            mark = str(args[0]["session_handle_token"])
            session = f"{PORTAL_PATH}/session/{name}/{mark}"
            self.sessions.append(session)
            note["tokens_valid"] = valid(token, "mluva_") and valid(mark, "mluva_session_")
            if self.scenario in ("method-error", "no-portal-keys"):
                error = "portal.Error.NotAllowed" if self.scenario == "method-error" else "DBus.Error.UnknownInterface"
                self.refuse(message, f"org.freedesktop.{error}")
                return
            if self.scenario == "bad-session":
                results["session_handle"] = f"{PORTAL_PATH}/session/foreign/token"
            elif self.scenario != "missing-session":
                results["session_handle"] = session
        else:
            self.binds += 1
            wanted = [(str(key), entry) for key, entry in args[1]]
            note.update(session_owned=self.sessions[-1] == args[0], parent=str(args[2]), token_valid=valid(token, "mluva_"))
            note["shortcuts"] = [
                {"id": key, "description": str(e["description"]), "trigger": str(e["preferred_trigger"])} for key, e in wanted
            ]
            if self.scenario == "invalid-shortcuts":
                results["shortcuts"] = "invalid"
            elif self.scenario == "dictionary-shortcuts":
                results["shortcuts"] = dbus.Dictionary({}, signature="sv")
            elif self.scenario == "invalid-description":
                results["shortcuts"] = listed([("toggle-recording-f9", {"description": dbus.UInt32(1)})])
            elif self.scenario != "missing-shortcuts":
                results["shortcuts"] = listed(
                    [(key, {"description": e["description"], "trigger_description": e["preferred_trigger"]}) for key, e in wanted]
                )
        code = 1 if self.scenario == "cancel-create" else 2 if self.scenario == "deny-bind" and member == "BindShortcuts" else 0
        pending = (self.scenario == "pending-create" and member == "CreateSession") or (
            self.scenario in ("pending-bind", "queued-key") and member == "BindShortcuts" and self.binds == 1
        )
        early = self.scenario in ("early", "alternate-early")
        if early:
            self.respond(handle, code, results)
        if self.scenario == "bad-request":
            self.answer(message, "u", dbus.UInt32(2))
        elif self.scenario == "foreign-request":
            self.answer(message, "o", f"{PORTAL_PATH}/request/foreign/token")
        else:
            self.answer(message, "o", handle)
        if pending:
            self.held = (handle, results)
        elif self.scenario == "invalid-response":
            self.signal(handle, REQUEST, "Response", "s", "bad")
        elif not early:
            self.respond(handle, code, results)

    def answer(self, message, signature: str = "", *body) -> None:
        reply = dbus.lowlevel.MethodReturnMessage(message)
        if signature:
            reply.append(*body, signature=signature)
        self.bus.send_message(reply)

    def refuse(self, message, name: str) -> None:
        self.bus.send_message(dbus.lowlevel.ErrorMessage(message, name, "PRIVATE_REMOTE_TEXT_MUST_NOT_ESCAPE"))

    def drive(self, step: dict) -> None:
        """Does what the desktop or the person would do."""
        op = step["op"]
        if op == "approve":
            handle, results = self.held
            self.respond(handle, 0, results)
            return
        session = f"{PORTAL_PATH}/session/foreign/token" if step.get("foreign") else self.sessions[step.get("session", 0) - 1]
        if op in ("Activated", "Deactivated"):
            self.signal(PORTAL_PATH, KEYS, op, "osta{sv}", session, step["id"], 1, {})
        elif op == "malformed-activation":
            self.signal(PORTAL_PATH, KEYS, "Activated", "s", session)
        elif op == "untyped-activation":
            self.signal(PORTAL_PATH, KEYS, "Activated", "usta{sv}", 0, step["id"], 1, {})
        elif op == "closed":
            self.bus.send_message(dbus.lowlevel.SignalMessage(session, SESSION, "Closed"))
        elif op == "changed":
            keys = listed([(item["id"], {"trigger_description": item["trigger"]}) for item in step["shortcuts"]])
            self.signal(PORTAL_PATH, KEYS, "ShortcutsChanged", "oa(sa{sv})", session, keys)
        elif op == "malformed-change":
            self.signal(PORTAL_PATH, KEYS, "ShortcutsChanged", "os", session, "bad")


def valid(token: str, start: str) -> bool:
    """Whether a token is `start` and 32 hexadecimal digits."""
    rest = token.removeprefix(start)
    return token != rest and len(rest) == 32 and all(c in "0123456789abcdef" for c in rest)


def listed(keys: list) -> dbus.Array:
    return dbus.Array([dbus.Struct((k, dbus.Dictionary(e, signature="sv")), signature="sa{sv}") for k, e in keys], signature="(sa{sv})")


class Field:
    """One window with a text field and a button, answering as GTK's entry does."""

    ACTIVE, EDITABLE, FOCUSED = 1, 7, 12

    def __init__(self, bus: dbus.bus.BusConnection, setup: dict) -> None:
        self.bus, self.setup = bus, setup
        self.text = list(setup.get("text", ""))
        start, end = sorted((setup.get("start", 0), setup.get("end", 0)))
        self.selection, self.caret = (start, end) if start != end else None, end
        self.focus = setup.get("focus", "field")
        self.edits = 0
        self.asked: list[str] = []

    def event(self, member: str, kind: str, first: int, second: int, path: str = "/field") -> None:
        message = dbus.lowlevel.SignalMessage(path, EVENTS, member)
        message.append(kind, first, second, dbus.Int32(0, variant_level=1), {}, signature="siiva{sv}")
        self.bus.send_message(message)

    def move_focus(self, to: str) -> None:
        if to != self.focus:
            self.event("StateChanged", "focused", 0, 0, f"/{self.focus}")
            self.focus = to
            self.event("StateChanged", "focused", 1, 0, f"/{to}")

    def select(self, start: int, end: int) -> bool:
        self.selection, self.caret = ((start, end) if start != end else None), end
        self.event("TextSelectionChanged", "", 0, 0)
        return True

    def put_caret(self, offset: int) -> bool:
        self.selection, self.caret = None, offset
        self.event("TextCaretMoved", "", offset, 0)
        return True

    def replace(self, start: int, end: int, text: str) -> bool:
        if start != end or text:
            self.edits += 1
        self.text[start:end] = list(text)
        self.selection = None
        self.event("TextChanged", "insert", start, len(text))
        return True

    def paste(self, text: str) -> None:
        """What the program itself does with its paste key: it replaces the selection."""
        start, end = self.selection or (self.caret, self.caret)
        self.replace(start, end, text)
        self.put_caret(start + (len(text.encode("utf-16-le")) // 2 if self.setup.get("utf16") else len(text)))

    def call(self, message):
        """The answer to a question, as a signature and its values."""
        path, member, args = message.get_path(), message.get_member(), message.get_args_list()
        here = path == "/field"
        name = self.bus.get_unique_name()
        self.asked.append(member)
        if member == "RegisterEvent" or member == "DeregisterEvent":
            return "", ()
        if member == "GetAttributes":
            return "a{ss}", ({},)
        if member == "GetChildren":
            below = {ROOT: ["/program"], "/program": ["/window"], "/window": ["/button", "/field"]}.get(path, [])
            return "a(so)", ([(name, child) for child in below],)
        if member == "GetState":
            bits = {self.ACTIVE} if path == "/window" else set()
            if path == f"/{self.focus}":
                bits.add(self.FOCUSED)
            if here and self.setup.get("editable", True):
                bits.add(self.EDITABLE)
            return "au", ([sum(1 << bit for bit in bits), 0],)
        if member == "GetRole":
            return "u", (40 if here and self.setup.get("kind") == "password" else 61 if here else 43,)
        if member == "GetInterfaces":
            return "as", (["org.a11y.atspi.Accessible", *(["org.a11y.atspi.Text", "org.a11y.atspi.EditableText"] if here else [])],)
        if member == "GrabFocus":
            # GTK 4 does not let another program move the keyboard.
            return "b", (False,)
        if member == "Get":
            value = {"CharacterCount": len(self.text), "CaretOffset": self.caret}[args[1]]
            return "v", (dbus.Int32(value, variant_level=1),)
        if member == "GetNSelections":
            return "i", (1 if self.selection else 0,)
        if member == "GetSelection":
            return "ii", self.selection or (0, 0)
        if member == "SetCaretOffset":
            return "b", (self.put_caret(int(args[0])),)
        if member in ("SetSelection", "AddSelection"):
            return "b", (self.select(int(args[-2]), int(args[-1])),)
        if member == "DeleteText":
            return "b", (self.replace(int(args[0]), int(args[1]), ""),)
        if member == "InsertText":
            return "b", (self.replace(int(args[0]), int(args[0]), str(args[1])),)
        return None


HELPER = """#!/bin/sh
bytes=0
%(before)s
case $0 in */wl-copy|*/xclip) cat > '%(root)s/clipboard.bin' 2>/dev/null; bytes=$(wc -c < '%(root)s/clipboard.bin') ;; esac
printf '%%s\\n' "${0##*/}|$*|$bytes" >> '%(root)s/trace'
%(after)s
"""


class Helpers:
    """A folder with stand-ins for the clipboard and paste-key programs, and the sockets of other programs."""

    def __init__(self, base: str, address: str) -> None:
        self.base, self.address, self.count = base, address, 0
        self.root, self.sockets, self.children = "", [], []

    def fresh(self, spec: dict) -> dict:
        """Lays out one case of the delivery fixture."""
        self.close()
        self.count += 1
        self.root = f"{self.base}/{self.count}"
        for part in ("bin", "r"):
            os.makedirs(f"{self.root}/{part}", mode=0o700)
        for name in spec.get("helpers", []):
            options = spec.get("helper_options", {}).get(name, {})
            before = "exec <&-; sleep 0.03" if options.get("close_stdin") else ""
            after = f"kill -{options['signal']} $$" if "signal" in options else f"exit {options.get('exit', 0)}"
            if spec.get("pastes") and name == "wtype":
                after = f"exec dbus-send --bus='{self.address}' --print-reply --dest={REGISTRY} /field test.Keys.Paste >/dev/null"
            path = f"{self.root}/bin/{name}"
            with open(path, "w", encoding="utf-8") as out:
                out.write(
                    "not an executable"
                    if spec.get("invalid_executable") == name
                    else HELPER % {"root": self.root, "before": before, "after": after}
                )
            os.chmod(path, 0o600 if spec.get("not_executable") == name else 0o700)
        if "socket_path" in spec:
            self.socket(spec["socket_path"].replace("$ROOT", self.root), spec.get("socket_kind", "live"), spec.get("socket_mode", 0o600))
        return {"root": self.root}

    def socket(self, path: str, kind: str, mode: int) -> None:
        bound = f"{self.root}/real-socket" if kind == "symlink" else path
        if kind in ("live", "stale", "symlink", "stream"):
            listener = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM if kind == "stream" else socket.SOCK_DGRAM)
            listener.bind(bound)
            if kind == "stream":
                listener.listen()
            if kind == "stale":
                listener.close()
            else:
                listener.setblocking(False)
                self.sockets.append(listener)
            if kind == "symlink":
                os.symlink(bound, path)
        elif kind == "file":
            open(path, "w", encoding="utf-8").close()
        elif kind == "directory":
            os.mkdir(path)
        if os.path.exists(path):
            os.chmod(path, mode)

    def untouched(self) -> bool:
        """Whether nothing was sent to ydotool's stand-in."""
        for listener in self.sockets:
            if listener.type == socket.SOCK_DGRAM:
                try:
                    listener.recv(64)
                    return False
                except BlockingIOError:
                    pass
        return True

    def hyprland(self, programs: list[str], responses: list) -> dict:
        """Starts processes with these names and answers the question for the active window in turn."""
        self.fresh({"helpers": ["wl-copy", "wtype"]})
        pids = []
        for name in programs:
            shutil.copy("/usr/bin/bash", f"{self.root}/bin/{name}")
            child = subprocess.Popen([f"{self.root}/bin/{name}", "-c", "read wait"], stdin=subprocess.PIPE)
            self.children.append(child)
            pids.append(child.pid)
        answers = []
        for response in responses:
            raw = response["raw"] if "raw" in response else json.dumps(response["json"])
            for at, pid in enumerate(pids):
                # A number, unless the case spells it as a text in its raw answer.
                quoted = str(pid) if "raw" not in response else f'"{pid}"'
                raw = raw.replace(f'"$PID{at}"', quoted).replace(f"$PID{at}", str(pid))
            answers.append(raw.encode())
        os.makedirs(f"{self.root}/r/hypr/fixture")
        listener = socket.socket(socket.AF_UNIX)
        listener.bind(f"{self.root}/r/hypr/fixture/.socket.sock")
        listener.listen()
        self.sockets.append(listener)

        def asked(_source, _condition) -> bool:
            if listener.fileno() < 0:
                return False
            caller, _ = listener.accept()
            if caller.recv(100) == b"j/activewindow":
                caller.sendall(answers.pop(0) if len(answers) > 1 else answers[0])
            caller.close()
            return True

        GLib.io_add_watch(listener.fileno(), GLib.PRIORITY_DEFAULT, GLib.IOCondition.IN, asked)
        return {"root": self.root, "pids": pids}

    def close(self) -> None:
        for listener in self.sockets:
            listener.close()
        for child in self.children:
            child.kill()
            child.wait()
        self.sockets, self.children = [], []


class Desktop:
    def __init__(self, folder: str) -> None:
        with open(f"{folder}/bus.conf", "w", encoding="utf-8") as out:
            out.write(CONFIG % f"{folder}/bus")
        self.daemon = subprocess.Popen(
            ["dbus-daemon", f"--config-file={folder}/bus.conf", "--nofork", "--print-address"], stdout=subprocess.PIPE, text=True
        )
        self.address = self.daemon.stdout.readline().strip()
        self.bus = dbus.bus.BusConnection(self.address)
        self.bus.add_message_filter(self.arrived)
        self.helpers = Helpers(folder, self.address)
        self.portal, self.field, self.enabled = Portal(self.bus, "normal"), Field(self.bus, {}), True
        for name in (PORTAL, REGISTRY, "org.a11y.Bus", "org.freedesktop.ScreenSaver", "org.freedesktop.login1"):
            self.bus.request_name(name)

    def arrived(self, _bus, message):
        if message.get_type() != 1 or message.get_interface() is None:
            return dbus.lowlevel.HANDLER_RESULT_NOT_YET_HANDLED
        interface = message.get_interface()
        if interface in (KEYS, REQUEST, SESSION, "org.freedesktop.host.portal.Registry"):
            self.portal.call(message)
        elif message.get_path() == "/org/a11y/bus":
            if message.get_member() == "Get":
                self.portal.answer(message, "v", dbus.Boolean(self.enabled, variant_level=1))
            else:
                self.portal.answer(message, "s", self.address)
        elif message.get_member() == "Paste":
            with open(f"{self.helpers.root}/clipboard.bin", encoding="utf-8", newline="") as clipboard:
                self.field.paste(clipboard.read())
            self.portal.answer(message)
        elif (answer := self.field.call(message)) is not None:
            self.portal.answer(message, answer[0], *answer[1])
        else:
            self.portal.refuse(message, "org.freedesktop.DBus.Error.UnknownMethod")
        return dbus.lowlevel.HANDLER_RESULT_HANDLED

    def command(self, line: str) -> dict:
        """Does one command of the test."""
        ask = json.loads(line)
        what = ask["do"]
        if what == "portal":
            self.portal = Portal(self.bus, ask["scenario"])
        elif what == "drive":
            self.portal.drive(ask["step"])
        elif what == "check":
            # The fixture was recorded with the identifier of the released app.
            expected = [{**note, "body": "cz.mluva.Blood"} if note["method"] == "Register" else note for note in ask["trace"]]
            return {"same": expected == self.portal.trace, "trace": self.portal.trace}
        elif what == "enabled":
            self.enabled = ask["value"]
        elif what == "leave":
            for value in (True, False):
                self.portal.signal("/org/freedesktop/ScreenSaver", "org.freedesktop.ScreenSaver", "ActiveChanged", "b", value)
                self.portal.signal("/org/freedesktop/login1", "org.freedesktop.login1.Manager", "PrepareForSleep", "b", value)
        elif what == "field":
            self.field = Field(self.bus, ask["setup"])
        elif what == "focus":
            self.field.move_focus(ask["to"])
        elif what == "caret":
            self.field.put_caret(ask["offset"])
        elif what == "selection":
            self.field.select(ask["start"], ask["end"])
        elif what == "helpers":
            return self.helpers.fresh(ask["spec"])
        elif what == "untouched":
            return {"untouched": self.helpers.untouched()}
        elif what == "hyprland":
            return self.helpers.hyprland(ask["programs"], ask["responses"])
        elif what == "observe":
            field = self.field
            return {
                "text": "".join(field.text),
                "caret": field.caret,
                "selection": field.selection,
                "edits": field.edits,
                "asked": field.asked,
            }
        return {}


def main() -> None:
    DBusGMainLoop(set_as_default=True)
    with tempfile.TemporaryDirectory(prefix="mluva-bus-") as folder:
        desktop = Desktop(folder)
        loop = GLib.MainLoop()

        def read(_source, _condition) -> bool:
            line = sys.stdin.readline()
            if not line:
                loop.quit()
                return False
            answer = desktop.command(line)
            desktop.bus.flush()
            print(json.dumps(answer), flush=True)
            return True

        # Unbuffered reading, so that a second line does not hide from the main loop.
        sys.stdin = os.fdopen(0, "r", buffering=1)
        GLib.io_add_watch(0, GLib.PRIORITY_DEFAULT, GLib.IOCondition.IN | GLib.IOCondition.HUP, read)
        print(json.dumps({"address": desktop.address}), flush=True)
        try:
            loop.run()
        finally:
            desktop.helpers.close()
            desktop.daemon.terminate()
            desktop.daemon.wait()


main()
