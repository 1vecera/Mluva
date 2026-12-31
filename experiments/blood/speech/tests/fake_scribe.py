# /// script
# requires-python = ">=3.11"
# dependencies = ["websockets>=13"]
# ///
"""A plain ws:// stand-in for ElevenLabs Scribe realtime.

Prints its address, serves one session and prints what it saw as one JSON line. The scenario is
`words` (default), `auth` (refuses the key in the handshake), `drop` (closes after the first
audio) or `split` (fragments and pings around the committed text).
"""

import asyncio
import base64
import json
import sys

from websockets.asyncio.server import serve

KEY = "synthetic-key"


async def session(socket, scenario: str, done: asyncio.Future) -> None:
    seen = {"path": socket.request.path, "key_ok": socket.request.headers.get("xi-api-key") == KEY}
    audio, chunks, commits = 0, 0, 0
    if scenario == "auth":
        await socket.send(json.dumps({"message_type": "auth_error", "error": f"bad key {KEY}"}))
    else:
        await socket.send(json.dumps({"message_type": "session_started", "session_id": "fake-1"}))
    async for message in socket:
        event = json.loads(message)
        assert event["message_type"] == "input_audio_chunk"
        audio += len(base64.b64decode(event["audio_base_64"], validate=True))
        chunks += 1
        if scenario == "drop":
            await socket.close()
        elif event.get("commit"):
            commits += 1
            text = json.dumps({"message_type": "committed_transcript", "text": f" segment {commits} příliš "})
            if scenario == "split":
                await socket.ping()
                await socket.send([text[:20], text[20:40], text[40:]])
            else:
                await socket.send(text)
        elif chunks % 5 == 0:
            await socket.send(json.dumps({"message_type": "partial_transcript", "text": f"heard {audio} bytes"}))
    done.set_result(seen | {"audio": audio, "chunks": chunks, "commits": commits, "close": socket.close_code})


async def main(scenario: str) -> None:
    done = asyncio.get_running_loop().create_future()
    async with serve(lambda socket: session(socket, scenario, done), "127.0.0.1", 0) as server:
        print(f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}/realtime", flush=True)
        print(json.dumps(await asyncio.wait_for(done, 60)), flush=True)


asyncio.run(main(sys.argv[1] if len(sys.argv) > 1 else "words"))
