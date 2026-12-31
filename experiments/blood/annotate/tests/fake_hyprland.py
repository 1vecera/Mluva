"""A stand-in for Hyprland's command socket. Prints `ready`, then every request as a line of JSON.

    fake_hyprland.py SOCKET ANSWERS     ANSWERS maps a request, or `eval` for any script, to its answers,
                                        the last one repeating; null closes without an answer.
"""

import json
import signal
import socket
import sys

signal.alarm(60)
answers = json.loads(sys.argv[2])
server = socket.socket(socket.AF_UNIX)
server.bind(sys.argv[1])
server.listen(8)
print("ready", flush=True)
while True:
    client, _ = server.accept()
    request = client.recv(65536).decode()
    left = answers["eval" if request.startswith("/eval ") else request]
    answer = left.pop(0) if len(left) > 1 else left[0]
    print(json.dumps(request), flush=True)
    if answer is not None:
        client.sendall((answer if isinstance(answer, str) else json.dumps(answer)).encode())
    client.close()
