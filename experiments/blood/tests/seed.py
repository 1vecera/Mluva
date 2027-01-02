"""Fills a private data folder with invented conversations, so that the pictures have something to show."""
import pathlib, sqlite3, sys

folder = pathlib.Path(sys.argv[1])
folder.mkdir(parents=True, exist_ok=True)
schema = pathlib.Path(__file__).resolve().parents[3] / "rust/mluva-core/src/schema.sql"
rows = [
    ("Weekly shop", "We need bread, eggs and two lemons.\n\n- oat milk\n- **coffee**, the dark one\n- candles", "copied", None),
    (None, "Tell the landlord the kitchen tap drips again and ask when somebody can come by.", "pasted", None),
    ("Talk outline", "# Opening\n\nStart with the question nobody asks. Then show `one` example.\n\n1. The problem\n2. The way out\n\n> Keep it under ten minutes.", "pasted", None),
    (None, "", "recognition-failed", "recordings/lost.wav"),
    ("How a dictation travels", "The words take one road:\n\n```mermaid\nflowchart LR\n  key[Press the key] --> hear(Record)\n  hear --> words{Any words?}\n  words -- yes --> paste[Paste]\n  words -. no .-> rest((Wait))\n```\n\n```mermaid\nsequenceDiagram\n  Phone->>Computer: sound\n  Computer-->>Phone: text\n```", "copied", None),
    (None, "Přidej do kalendáře zkoušku ve čtvrtek v šest večer a připomeň mi noty.", "copied", None),
]
with sqlite3.connect(folder / "history.sqlite3") as db:
    db.executescript(schema.read_text())
    for i, (title, text, outcome, audio) in enumerate(rows):
        if audio:
            (folder / "recordings").mkdir(exist_ok=True)
            (folder / audio).write_bytes(b"RIFF")
        db.execute(
            "INSERT INTO transcription_history (identifier, created_at, raw_text, delivered_text, mode, language_code, delivery_outcome,"
            " title, retained_audio_path, audio_retention_policy, recognition_route, recognition_ms, delivery_ms) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)",
            (f"00000000-0000-4000-8000-{i:012d}", f"2026-12-3{1 if i < 2 else 0}T1{9 - i}:05:00+00:00", text, text, "dictation", "eng", outcome,
             title, str(folder / audio) if audio else None, "failures", "scribe-v3-realtime", 180 + i, 12),
        )
