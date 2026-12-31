# Mluva in Blood: where it stands

31 December 2026, Blood 0.0.28. The whole app runs as one Blood program: dictation, the windows, settings, history, local models, meetings, agent sessions, drawing on the screen and the phone page. [PARTS.md](PARTS.md) has the list of parts with the state of each.

## Start it

    experiments/blood/tools/setup && experiments/blood/build.sh   # once, about a minute
    experiments/blood/run.sh                                      # F8 starts and stops, or hold it while you speak

`install/from-source.sh --widget --autostart` installs it for good, with a button in the Omarchy bar. `mluva-blood-install uninstall` takes it away again.

It lives beside the installed Mluva: name `mluva-blood`, window class `mluva-blood`, settings in `~/.config/mluva-blood`, data in `~/.local/share/mluva-blood`, keys F8 (dictate), F6 (agent) and F4 (keep). It reads the provider keys where Mluva keeps them.

## How it is built

| Folder | Job | Blood lines |
| --- | --- | ---: |
| `app/` | Windows, overlay, settings, the dictation worker and the desk that delivers and saves | 7,500 |
| `words/` | Vocabulary, corrections, snippets, spoken structure, difference, Markdown | 2,300 |
| `speech/` | The cloud services, live and batch, and their keys | 2,000 |
| `desktop/` | D-Bus client, global keys, exact text fields, devices, theme | 1,900 |
| `annotate/` | Ink, pins, screen pictures and the sheet for agents | 1,900 |
| `store/` | Settings, history, retention, diagnostics | 1,800 |
| `agents/` | Herdr sessions, sending once, spoken status | 1,700 |
| `local/` | Whisper, Parakeet and Qwen on this computer | 900 |
| `meeting/` | Both sides of a conversation, archive and export | 850 |
| `install/`, `widget/` | Installer and the bar button | 750 |
| `phone/` | The page a phone records with | 750 |
| `account/` | Sign-in, text sync and live words between devices | 1000 |

That is 22,000 lines of Blood, with 5,800 lines of tests, against 62,500 lines of Rust and QML in the present parts. Each package has one `platform.blood` for what differs between systems. `vendor/` is Blood's own `ui`, copied in by `tools/setup` and ignored by git.

## Check it

- `tools/blood test PACKAGE` for each folder above; the app's own package is called `mluva`. 245 tests.
- `tests/private.sh OUT SCRIPT` runs the app on an invisible Sway with its own buses. The scripts are `scene.sh` (dictation), `window.sh` (clicks, keys and pictures), `local.sh`, `ink.sh`, `meeting.sh`, `agent.sh`, `account.sh` and `phone.sh`.
- `tools/blood build mluva.main --emit ir --target macos-arm64 -o tmp/mac` compiles it for macOS.

Tried only on the invisible desktop, with stand-ins for the microphone and the services: the keys, the drawing keys and meetings. The real ElevenLabs service and the real Qwen model on the graphics card were both used.

## Not Blood

| What | Through |
| --- | --- |
| Sound in and out | `pw-record`, `pw-dump`, `pw-play` |
| Network and TLS | libcurl, `curl` |
| Clipboard and key presses | `wl-copy`, `wl-paste`, `wtype`, `ydotool` |
| Keyring | `secret-tool` |
| Screen pictures | `grim` |
| Sign-in signatures and sound files of the phone page | OpenSSL, `ffmpeg` |
| Local models | the present Whisper, Parakeet and Qwen workers |
| Drawing below `ui` | wgpu-native, FreeType, HarfBuzz, Fontconfig |
| The bar button | QML, because the Omarchy bar loads nothing else |

## What Blood taught us

- A fetched package may not include headers outside itself, so `ui` with wgpu has to be a workspace member. That is why `vendor/` exists.
- Clang 23.1.5 miscompiles some vectorised loops; `tools/wgpu-clang` turns vectorising off.
- `ui.app.Runner` cannot place a layer-shell window, so the app stages the request itself, and only one new layer window can open in a turn.
- `v.on_input` belongs to the box that was closed last, so it is called after the box, not inside it.
- `std.sys.Env` may not be used on a worker thread, so every value from the environment is read once at start.
- A child process ends with the thread that started it, so a local model stays on the worker thread.
- `sh.fd(...)` lets a socket wake the window loop, which keeps the worker threads simple.
- Tasks, descriptors, channels and mutexes are linear: the compiler refuses a program that forgets one.
- One syntax error in any workspace member blocks every package, so parallel work needs a copy of the workspace per piece (`tools/workspace`).
