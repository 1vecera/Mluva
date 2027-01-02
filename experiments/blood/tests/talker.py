# /// script
# requires-python = ">=3.11"
# dependencies = ["websockets>=13"]
# ///
"""A stand-in for the speech service that says a long text as fast as a person, and corrects a word now and then. TALK_TEXT is another text to say."""

import asyncio
import json
import os
import time

from websockets.asyncio.server import serve

TEXT = (os.environ.get("TALK_TEXT") or
    "This is a long dictation that runs over many lines so that the recorder has to follow it. The rows glide upwards a little "
    "before the next one is needed, and a word that was misheard is put right where it stands. Příliš žluťoučký kůň úpěl ďábelské "
    "ódy, and then we go on in English for a while, because the view must never jump, however fast somebody talks. When the "
    "speaker stops, the last words are still there to read, and the text goes where it belongs."
).split() * int(os.environ.get("TALK", "1"))
WORDS_PER_SECOND = 7


async def session(socket) -> None:
    await socket.send(json.dumps({"message_type": "session_started", "session_id": "talker"}))
    started = None
    async for message in socket:
        started = started or time.monotonic()
        said = min(len(TEXT), 1 + int((time.monotonic() - started) * WORDS_PER_SECOND))
        words = TEXT[:said]
        if json.loads(message).get("commit"):
            await socket.send(json.dumps({"message_type": "committed_transcript", "text": " ".join(words)}))
        else:
            if said % 6 in (1, 2):
                words = [*words[:-1], words[-1][::-1]]
            await socket.send(json.dumps({"message_type": "partial_transcript", "text": " ".join(words)}))


async def main() -> None:
    async with serve(session, "127.0.0.1", 0) as server:
        print(f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}/realtime", flush=True)
        await asyncio.Future()


asyncio.run(main())
