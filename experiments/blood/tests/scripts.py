"""Adds two conversations to a private data folder: a line in each script with some emoji, and 2,000 Chinese characters."""
import pathlib, sqlite3, sys

LINES = """中文 今天下午三点开会，请带上你的笔记本。
日本語 明日の会議は午後三時から始まります。
한국어 내일 오후 세 시에 회의가 있습니다.
العربية: الاجتماع غدا في الساعة الثالثة
עברית: הפגישה מחר בשעה שלוש
हिन्दी कल दोपहर तीन बजे बैठक है।
ไทย พรุ่งนี้มีประชุมตอนบ่ายสามโมง
বাংলা আগামীকাল তিনটায় সভা
தமிழ் நாளை மூன்று மணிக்கு கூட்டம்
ქართული ხვალ სამ საათზე · Հայերեն վաղը ժամը երեքին · አማርኛ ነገ
Ελληνικά αύριο στις τρεις · Русский завтра в три · Čeština zítra ve tři
Emoji 😀 👍🏽 👩‍💻 👨‍👩‍👧 🇨🇿 ❤️ ✅ 1️⃣ 🎉 plain text"""
han = "天地玄黄宇宙洪荒日月盈昃辰宿列张寒来暑往秋收冬藏闰余成岁律吕调阳云腾致雨露结为霜金生丽水玉出昆冈剑号巨阙珠称夜光果珍李柰菜重芥姜海咸河淡鳞潜羽翔龙师火帝鸟官人皇始制文字乃服衣裳"
with sqlite3.connect(pathlib.Path(sys.argv[1]) / "history.sqlite3") as db:
    for i, (title, text) in enumerate([("2,000 characters", (han * 30)[:2000]), ("Every script 你好 😀", LINES.replace("\n", "\n\n"))]):
        db.execute(
            "INSERT INTO transcription_history (identifier, created_at, raw_text, delivered_text, mode, language_code, delivery_outcome,"
            " title, audio_retention_policy, recognition_route, recognition_ms, delivery_ms) VALUES (?,?,?,?,'dictation','zho','copied',?,'failures','scribe-v3-realtime',180,12)",
            (f"00000000-0000-4000-9000-{i:012d}", f"2026-12-31T2{i}:05:00+00:00", text, text, title))
