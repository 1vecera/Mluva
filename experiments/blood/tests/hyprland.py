"""Hyprland's command socket for the private desktop, answered from Sway: keys are only noted, not bound."""
import json, os, re, socket, subprocess, threading

folder = os.path.join(os.environ["XDG_RUNTIME_DIR"], "hypr", os.environ["HYPRLAND_INSTANCE_SIGNATURE"])
os.makedirs(folder, exist_ok=True)
where = os.path.join(os.environ["XDG_RUNTIME_DIR"], "pointer")
notes: dict[str, list[str]] = {}


def sway(kind: str):
    return json.loads(subprocess.run(["swaymsg", "-rt", kind], capture_output=True, text=True).stdout)


def windows(node, found):
    for child in node["nodes"] + node["floating_nodes"]:
        if child.get("pid"):
            r = child["rect"]
            found.append({"at": [r["x"], r["y"]], "size": [r["width"], r["height"]], "mapped": True, "hidden": False,
                          "workspace": {"id": 1}, "focusHistoryID": 0 if child["focused"] else 1, "class": child.get("app_id") or ""})
        windows(child, found)
    return found


def answer(request: str) -> str:
    if request.startswith("/eval "):
        table = re.search(r"_G\.(mluva_blood_annotation|mluva_blood_binds) = \{", request)
        for name in re.findall(r"_G\.(mluva_blood_\w+) = nil", request) + ["mluva_blood_annotation"] * ("binding:remove" in request and not table):
            notes.pop(name, None)
        if table:
            notes[table[1]] = re.findall(r'hl\.bind\("([^"]+)".*?description = "([^"]+)"', request)
        print(request, flush=True)
        return "ok"
    if request == "j/binds":
        return json.dumps([{"key": k, "modmask": 0, "description": d} for binds in notes.values() for k, d in binds])
    if request == "j/monitors":
        return json.dumps([{"name": o["name"], "x": o["rect"]["x"], "y": o["rect"]["y"], "width": o["rect"]["width"], "height": o["rect"]["height"],
                            "scale": 1.0, "transform": 0, "activeWorkspace": {"id": 1}} for o in sway("get_outputs")])
    if request == "j/clients":
        return json.dumps(windows(sway("get_tree"), []))
    if request == "j/cursorpos":
        x, y = open(where).read().split()
        return json.dumps({"x": float(x), "y": float(y)})
    return "unknown request"


def serve(name: str, work):
    server = socket.socket(socket.AF_UNIX)
    path = os.path.join(folder, name)
    if os.path.exists(path): os.remove(path)
    server.bind(path)
    server.listen(16)
    while True:
        work(server.accept()[0])


def reply(client):
    client.sendall(answer(client.recv(65536).decode()).encode())
    client.close()


held = []
threading.Thread(target=serve, args=(".socket2.sock", held.append), daemon=True).start()
serve(".socket.sock", reply)
