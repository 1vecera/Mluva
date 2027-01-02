# Mluva in Blood: where it stands

31 December 2026, Blood 0.0.28. The whole app runs as one Blood program: dictation, the windows, settings, history, local models, meetings, agent sessions, drawing on the screen, the phone page and account sync. The same source builds a Mac program. [PARTS.md](PARTS.md) has the list of parts with the state of each.

## Start it

    experiments/blood/tools/setup && experiments/blood/build.sh   # once, about a minute
    experiments/blood/run.sh                                      # F8 starts and stops, or hold it while you speak

`install/from-source.sh --widget --autostart` installs it for good, with a button in the Omarchy bar; `--gnome` adds a panel menu and a recording bar to GNOME Shell. `mluva-blood-install uninstall` takes it away again.

It lives beside the installed Mluva: name `mluva-blood`, window class `mluva-blood`, settings in `~/.config/mluva-blood`, data in `~/.local/share/mluva-blood`, keys F8 (dictate), F6 (agent), F4 (keep), Shift+F8 (latest words) and Ctrl+Alt+Shift+Escape (cancel). It reads the provider keys where Mluva keeps them and keeps a key you type here in an entry of its own. A second small process gives the keys back to the desktop if the app dies.

From a terminal: `build/mluva-blood toggle`, `cancel`, `history`, `settings`, `watch`, and `agents list`, `select`, `record`, `status` and `clear` to talk to an agent session.

## How it is built

| Folder | Job | Blood lines |
| --- | --- | ---: |
| `app/` | Windows, overlay, settings, the dictation worker and the desk that delivers and saves | 8,400 |
| `words/` | Vocabulary, corrections, snippets, spoken structure, difference, Markdown | 2,300 |
| `speech/` | The cloud services, live and batch, and their keys | 2,100 |
| `desktop/` | D-Bus client, global keys, exact text fields, devices, theme, screen lock and sleep | 2,100 |
| `annotate/` | Ink, pins, screen pictures and the sheet for agents | 1,900 |
| `store/` | Settings, history, retention, diagnostics | 1,800 |
| `agents/` | Herdr, Claude, Codex, Antigravity and OpenCode sessions, sending once | 2,300 |
| `local/` | Whisper, Parakeet and Qwen on this computer | 900 |
| `meeting/` | Both sides of a conversation, archive and export | 850 |
| `install/`, `widget/`, `gnome/` | Installer, the bar button and the GNOME status | 750 |
| `phone/` | The page a phone records with | 750 |
| `account/` | Sign-in, text sync and live words between devices | 1,000 |

That is 24,500 lines of Blood with 6,400 lines of tests, against 62,500 lines of Rust and QML in the present parts. Beside it stand 600 lines of C and Objective-C for the system libraries. Each package has one `platform.blood` for what differs between systems. `vendor/` is Blood's own `ui`, copied in by `tools/setup` and ignored by git.

## Check it

- `tools/blood test PACKAGE` for each folder above; the app's own package is called `mluva`. 266 tests.
- `tests/private.sh OUT SCRIPT` runs the app on an invisible Sway with its own buses. The scripts are `scene.sh` (dictation), `window.sh` (clicks, keys and pictures), `local.sh`, `ink.sh`, `meeting.sh`, `agent.sh`, `agents.sh` (the same from the command line), `codex.sh` (a Codex thread, another machine and a session that dies), `wheel.sh` (its keys), `account.sh`, `phone.sh`, `phone_more.sh` (sending at stop, repeats, an end from the computer, a lost phone), `quiet.sh` (Incognito leaves nothing), `trouble.sh` (what must not lose words when something breaks) and `server.sh` (a speech server of your own).
- On a laptop the window stands after 0.25 seconds, takes 150 MB (45 MB of its own) and under 1 % of a core at rest. The program is 13 MB.

Tried only on the invisible desktop, with stand-ins for the microphone and the services: the keys, the drawing keys and meetings. The real ElevenLabs service and the real Qwen model on the graphics card were both used.

## Not Blood

| What | Through |
| --- | --- |
| Sound in and out | `pw-record`, `pw-dump`, `pw-play` |
| Network and TLS | libcurl, `curl` |
| Clipboard and key presses | `wl-copy`, `wl-paste`, `wtype`, `ydotool` |
| Keyring | `secret-tool` |
| Global keys | the desktop portal, or `hyprctl` on Hyprland |
| Screen pictures | `grim` |
| Sign-in signatures and sound files of the phone page | OpenSSL, `ffmpeg` |
| Local models | the present Whisper, Parakeet and Qwen workers |
| Drawing below `ui` | wgpu-native, FreeType, HarfBuzz, Fontconfig |
| The bar button | QML, because the Omarchy bar loads nothing else |
| The GNOME status | JavaScript, for the same reason |
| Dragging the recorder | `tools/vendor.patch`, 150 lines of C in Blood's `ui`, because a layer surface cannot be moved from Blood |

## On a Mac

`tools/setup && ./build.sh` on Apple silicon builds the same program, and `install/mac-app.sh` packs `build/Mluva Blood.app`. Sound goes through Core Audio, keys and paste through the system's own calls, the network through the system's TLS and saved keys through the login keychain.

It does what the present Mac app does: a paste only into the very field and window of the start and never while a password is typed, an item in the menu bar with the same entries, opening at login, drawing with the held key and pins over every screen, the permissions with their buttons in the first start and under Settings → Privacy, and spoken agent replies. `desktop/mac.m` only tells facts and does single things; `desktop/mac.blood`, `annotate/mac.blood` and `app/mac.blood` decide, and their tests run on Linux too. Raw pictures of the screen stay in the program's memory, because a Mac has no folder that lives there.

All tests that are not about Linux pass there. The program has not been opened on one, so everything that needs a screen, a microphone or a permission still waits for its first try.

A Mac has no meetings, local models or phone page, no installer, and forgets the account sign-in when it ends. While its menu is open the windows stand still; a recording goes on.

## What Blood could not do

- Hear a microphone, play sound, press a key in another program or listen for a global key. The system tools above do that.
- TLS that its makers call safe, so the network goes through libcurl.
- Laying out lines that mix directions: Arabic and Hebrew phrases read right, but the caret and the selection in them run from the left, and in the recorder and in titles a row that starts with Arabic or Hebrew mirrors its Latin words and numbers, while in other rows several such words stand in left-to-right order.
- Speak to a screen reader on Linux.
- Run inside the Omarchy bar or GNOME Shell. The bar button is QML and the GNOME status is JavaScript; both follow `mluva-blood watch`. The GNOME one was checked only against stand-ins for the Shell (`gnome/tests/check.sh`).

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
