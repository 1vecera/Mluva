# Mluva in Blood: where it stands

31 December 2026, Blood 0.0.28. The first line works: hold a key, speak, see the words, and they are pasted where you type.

## Start it

    experiments/blood/tools/setup && experiments/blood/build.sh   # once
    experiments/blood/run.sh                                      # hold F8 and speak; Ctrl+C ends it

It has its own window class (`Mluva Blood`), socket (`$XDG_RUNTIME_DIR/mluva-blood.sock`) and key, and stores nothing. It reads the ElevenLabs key from the keyring the way Mluva does. `MLUVA_BLOOD_KEY`, `MLUVA_BLOOD_LANGUAGE` and `MLUVA_BLOOD_MICROPHONE` change the key, the language and the input.

## How it is built

| File | Job |
| --- | --- |
| `app/main.blood` | Program, window loop, command line |
| `app/control.blood` | Socket that the key binding talks to |
| `app/engine.blood` | One dictation: sound, words, insertion, on its own thread |
| `app/overlay.blood`, `app/wrap.blood`, `app/theme.blood` | What is drawn, with Blood's `ui` |
| `app/platform.blood` | What differs between operating systems (only the keyring call in `speech/credentials.blood` is still outside) |
| `speech/` | Scribe realtime client; `websocket.c` is the thin door to libcurl |
| `vendor/` | Blood's `ui` source, copied in by `tools/setup`, ignored by git |

## Check it

- `tools/blood test mluva` (5 tests) and `tools/blood test speech` (10 tests).
- `MLUVA_TEST_PCM=<raw 16 kHz mono PCM> tests/stage.sh` runs the whole line on an invisible Sway with a stand-in microphone and server, and prints the text that landed. With `ELEVENLABS_API_KEY` set it uses the real service.
- `tools/blood build mluva.main --emit ir --target macos-arm64 -o tmp/mac` shows that the app still compiles for macOS.

Not tried: `run.sh` on a real Hyprland with a real microphone. Its binding passes `Hyprland --verify-config`.

## Not Blood yet

- Sound in: `pw-record`. Clipboard and paste: `wl-copy`, `wtype`. Keyring: `secret-tool`. Network: libcurl.
- Drawing below `ui`: wgpu-native, FreeType, HarfBuzz, Fontconfig.
- The global key: a Hyprland binding that runs the program with `press` and `release`.

## What Blood taught us

- A fetched package may not include headers outside itself, so `ui` with wgpu has to be a workspace member. That is why `vendor/` exists.
- Clang 23.1.5 miscompiles some vectorised loops; `tools/wgpu-clang` turns vectorising off.
- `ui.app.Runner` cannot place a layer-shell window, so the app stages the request itself, as `Window.open_layer` does.
- `std.sys.Env` may not be used on a worker thread, so the key is read once at start. A keyring that is locked then needs a restart.
- `sh.fd(...)` lets a socket wake the window loop, which makes a worker thread simple.
- A linear task must be joined, a linear descriptor closed; the compiler refuses the program otherwise.

## Next, in order

1. macOS: build on a Mac, Core Audio capture, global key, overlay position.
2. Overlay to full likeness: smooth scroll with look-ahead, revision fade, drag, position setting.
3. The rest of rows 1 to 8 in [PARTS.md](PARTS.md), then settings, history and the main window in `ui`.
