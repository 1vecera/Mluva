# Changelog

This file records user-visible Mluva releases.

## 2.5.5 — 2026-12-31

- Show transcripts, titles and snippets that contain `&` or `<` in History, Meetings and Personalization. Their rows were empty, and GTK wrote the whole text to the system journal each time the list was drawn. Lines already in the journal stay there until it rotates.

## 2.5.4 — 2026-12-31

- Fix F12 messages that were kept as a draft instead of sent. Rebuilding a long History held the window for more than a second after a dictation, and Mluva took that for the computer sleeping and dropped the send. The countdown now waits for the window and then delivers, and History is rebuilt only when it is shown.
- Get a desktop notification, naming the session, when an F12 message did not go out and you did not stop it yourself. The text stays in Mluva.
- Keep the F12 wheel open when the chosen session is gone or blocked, so another can be chosen.
- List a Claude Code session started through a launcher in Herdr once on the wheel, not twice.

## 2.5.3 — 2026-11-30

- See which machine each session runs on in the Linux F12 wheel. When a remote session is present, the wheel shows the machine beside each shortcut and highlights remote machine names in bold with the theme accent. Hover over a shortened machine name to read it in full.

## 2.5.2 — 2026-11-25

- Choose connected remote Herdr Core agents from the agent dictation wheel and send a finished note to their machine and terminal address.
- Check the remote terminal's creation time and foreground process before sending, and report a lost acknowledgement as unconfirmed without retrying.

Remote delivery was exercised with synthetic Core peers and an isolated application; a real remote send remains unverified. Herdr Core checks identity and sends in separate calls, so a replacement between them remains possible.

## 2.5.1 — 2026-11-25

- Match screen highlights to Microsoft MAI batch transcription using provider word timestamps, including after realtime fallback. Existing annotation summaries retain their 12-keyframe limit.
- Show one recording overlay across monitors and preserve the Omarchy widget theme on Qt 6.12.

The Microsoft batch route and agent delivery were checked with synthetic peers; no live Microsoft request or combined highlight recording was made. The cause of the reported silence disconnect remains unconfirmed.

## 2.5.0 — 2026-11-03

- Choose Microsoft MAI-Transcribe-2 (listed first and labelled Suggested), xAI Grok Voice Transcribe 2.0 or Mistral Voxtral 3 in Settings → Providers, beside ElevenLabs Scribe, a local model and a compatible endpoint. Existing installations keep the provider they saved.
- Pick Realtime or Batch for every cloud provider, with its price per audio hour beside the choice. Batch sends the finished recording at Stop and is never reported as a fallback.
- Read **Why these providers** on the Providers page: a 62-clip Czech and English benchmark of word error rate, delay and price for every route, and why Alibaba Fun-ASR is not offered.
- Keep each cloud key in its own desktop-keyring entry (`provider microsoft`, `xai`, `mistral`), with environment aliases and managed-launcher support. The Azure Speech region is a setting, never a secret.
- When a realtime stream fails, ends with words it never finished, or returns no text for a recording of a second or more, Mluva recognizes the retained recording in batch and says so. The new routes are Experimental.
- Settings saved by this release stay readable by 2.4.0 until you choose a new provider, mode or region.

The new routes were exercised against local protocol peers, a full capture session and the isolated desktop runner, and once each against the live services with public clips. Physical microphone and Hyprland acceptance remain unverified, and the macOS app, which still dictates with ElevenLabs only, mirrors the two new settings in Swift that was not built here. ElevenLabs keeps its released behavior, including accepting an empty realtime result. Microsoft MAI is a preview without an SLA; the Azure free tier allows one live stream at a time and Mistral's entry tier returns HTTP 429 on bursts, neither of which was provoked against the live services. [Provider evidence](docs/verification/cloud-providers/README.md) · [Release verification](docs/verification/release-2.5.0/README.md).

## 2.4.0 — 2026-10-16

- Sign into the same account from native Mluva and [Mluva on the web](https://mluva.danielvecera.com). The main toolbar's Account sync icon opens sign-in and device controls directly; browser returns show connection status or recovery guidance.
- Share new recordings by explicit opt-in, choose named receiving devices, and keep shared originals, edits, completed rewrites and history consistent across desktop and web. Existing private history stays local until explicitly shared.
- Preserve native provider choices, local models and offline capture. Account sync carries text only; native microphone audio is not uploaded for sync. Incognito pauses account sharing.
- Deliver the account onboarding improvements and a matching native app and Omarchy widget. The hosted microphone and web rewrite providers remain disabled; the existing private phone bridge remains supported during migration.

Native and browser workflows were verified with isolated synthetic peers; the prior canonical-domain deployment has separate live account evidence. Physical phone/Wayland permission handling and Daniel's specific sign-in failure remain unverified. Existing Experimental labels remain unchanged. [Account verification](docs/verification/account-sync/README.md) · [Toolbar verification](docs/verification/native-sync-entry/README.md).

## 2.3.0 — 2026-10-11

- Stream the phone microphone into the native PC recording session, with live words in the desktop widget and phone preview. Stop on either device controls the same session; the PC microphone stays closed.
- Preserve the native provider, language, rewrite, History and retention choices for phone recordings. Keep ordered PCM, duplicate rejection, disconnect cancellation and recoverable phone audio.
- Add the separate Mluva Everywhere companion with accounts, named devices, bidirectional live text, cloud history, export and recovery. Its AWS template uses Lambda, API Gateway, Cognito, DynamoDB and a private S3 origin behind CloudFront.
- Distribute matching native app and Omarchy widget packages. Cloud speech remains disabled until its additional latency is measured against the 100 ms requirement.

Physical phone browsers and device-lock interruptions remain unverified. The hosted companion keeps independent cloud text history; it does not migrate native History or insert into another application's field. Existing Experimental desktop features retain their labels.

## 2.2.2 — 2026-10-06

- Release a matching native app and Omarchy widget with all existing 2.2.1 runtime fixes. This release changes version metadata and acceptance guidance; it adds no new runtime feature or paste repair.
- Replace exhaustive Python and pixel-perfect parity requirements with a [short main-functionality checklist](docs/functional-checklist.md). Preserve existing tests, data protections, diagnostics and bounded platform limits.

Settings, History and model caches remain upgrade-compatible. The managed models remain Whisper Tiny, Parakeet v3 and default Qwen3-ASR 1.7B. Existing Experimental labels and the Chromium Command mixed-Unicode limitation remain unchanged.

## 2.2.1 — 2026-10-06

- Fix automatic dictation and Live paste over Chromium selections whose accessibility offsets are incorrect, including emoji. Preserve the browser's actual highlight and send one guarded clipboard paste.
- Keep changed selections, edited fields and stale targets clipboard-only. Track only numeric accessibility events and metadata; automatic delivery never reads field text.
- Report a paste as unconfirmed when metadata cannot verify the complete insertion, including identical replacements. Keep the full text on the clipboard without an automatic retry.
- Release a matching native app and Omarchy widget, preserving settings, History and the three local models. [Verification and limits](docs/verification/browser-direct-transport/README.md#chromium-selection-preserved-for-automatic-delivery).

Explicit Command capture of mixed-Unicode selections in Chromium remains unresolved. Physical keys/audio, desktop permissions, Wayland Chromium and complete Rust UX parity remain unverified. Automatic paste, Live rewrite and screenshot context remain Experimental.

## 2.2.0 — 2026-10-06

- Keep the Omarchy recorder visible when continuing a finished recording, including the continued text and correct recording controls.
- Keep collapsed Rewrite controls out of startup and review focus. Opening Rewrite remains explicit, its last open/closed choice is remembered, and the empty request hides its caret.
- Activate Chromium's accessible web fields from the native target tracker, including browsers started after Mluva. System accessibility must already be enabled; exact-target and text-read privacy guards remain in place.
- Verify recording, Command and Live through Firefox and Chromium with fifteen workflows and 102 complete states per browser, plus installed Wayland app/widget, narrated screenshot, Codex SDK and local-model comparisons. [Evidence and remaining limits](docs/rust-port-acceptance-review.md).
- Release a matching native app and Omarchy widget. Preserve settings, History and model caches, with Qwen3-ASR 1.7B as the default alongside Parakeet v3 and Whisper Tiny.

Chromium's incorrect mixed-Unicode selection/replacement remains open. Physical keys/audio, desktop permissions and broader platform acceptance remain unverified; complete Rust UX parity and general performance improvements are not certified. Automatic paste, Live rewrite and screenshot context remain Experimental.

## 2.1.0 — 2026-10-05

- Release a matching native app and Omarchy widget with expanded verification of Meeting title/export/deletion, History recovery and Live rewriting through the installed Codex SDK.
- Verify the collapsed Rewrite default and both remembered choices across normal Quit/relaunch processes. Retain the 2.0.2 paste and Rewrite behavior, settings, History and the three local models, with Qwen3-ASR 1.7B as the default.
- Publish renewed startup, navigation and paced Qwen recording measurements against immutable 1.6.0. Startup time and application memory are lower in the recorded sample; navigation and recording do not establish a general speedup. [Evidence and limits](docs/verification/rust-release-performance/README.md).

This minor release is a verification milestone. Physical inputs, broader platform acceptance and complete Rust UX parity remain open; experimental feature labels are unchanged.

## 2.0.2 — 2026-10-05

- Hide manual Rewrite controls by default and remember the last expanded or collapsed choice. Collapsing preserves an unsent request; explicit rewrite commands reveal the controls.
- Hide the caret while the empty rewrite request shows its placeholder. Typing restores normal editing.
- Verify native automatic text delivery and Codex screenshot attachment with the accompanying Ghostty/Omarchy workstation fix: restore distinct text and image shortcuts, and route Super+V by clipboard format. This configuration repair is maintained in [mac-bootstrap](https://github.com/1vecera/mac-bootstrap/pull/22), separately from the app package.

## 2.0.1 — 2026-10-05 (local release)

- Restricted inherited Codex model/tool capabilities during text-only rewriting.
- Bound Qwen and Codex processes and their private resources to the application's lifetime. Incomplete Qwen responses now respect the overall recognition timeout.
- Restored released Capture shortcut guidance, recording feedback during cancellation and recovery audio filenames.
- Fixed the recording error widget remaining visible after successful History Retry.
- Kept existing settings, History and model caches. The three local model choices remain Whisper Tiny, Parakeet v3 and default Qwen3-ASR 1.7B. Complete UX and physical/platform acceptance remain open.

## 1.6.0 — 2026-09-30

- Fixed automatic paste from Omarchy keyboard recording: bind F9 to `mluva-shell global-record` to capture the target at Start. Bar/button recording remains clipboard-only, including when stopped from another control.
- Fixed Firefox fields whose accessibility insertion silently did nothing, and initialized the focused field when the accessibility tracker starts. Firefox uses the guarded keyboard path; changed targets stay clipboard-only.
- Added experimental screenshot context to recordings and saved conversations through `mluva-shell screenshot` and an F10 binding. Omarchy's region picker attaches ordered images with recording offsets; supported rewrite models receive their pixels.
- Added **Add narration** to the optional upgraded Tensaku editor: choose an area, dictate a fresh phrase and stop to save a text box into the screenshot. Escape cancels without uploading the annotation audio. The main narration can continue recording.
- Attached screenshots follow History retention and deletion. Incognito and Scratchpad cannot capture screenshots. App and widget share version 1.6.0; a separate prebuilt Tensaku package is available for Omarchy x86_64, alongside its complete source patch and notices.

Linux tests and disposable native GTK/Wayland checks passed, including the actual installed app, picker and editor. Physical F9/F10 and the user's microphone were not exercised; both automatic paste and screenshot context remain Experimental.

## 1.5.4 — 2026-09-30

- Fixed automatic paste into Hyprland terminals that expose no accessibility text field. Delivery requires the same focused window and owning terminal process immediately before paste, and never activates another window.
- Symbolic terminal paste uses Ctrl+Shift+V so it reads the clipboard, including on default Foot where Shift+Insert reads the primary selection.
- X11 sessions use xclip and xdotool even when Wayland tools are installed. Clipboard recovery and one-attempt delivery remain available when the target changes or insertion cannot be confirmed.

## 1.5.3 — 2026-09-29

- Fixed keyboard fallback for captured terminal targets: Foot, Alacritty, Ghostty, Kitty and WezTerm use Shift+Insert instead of Ctrl+V.
- Removed layout-dependent ydotool letter-key injection, which could send Ctrl+K on Dvorak. Ordinary targets use symbolic wtype or X11 xdotool; if only ydotool is available, text stays on the clipboard. Omarchy setup now installs wtype.
- Added the root Omarchy plugin manifest to the main Mluva repository. App and widget share this release and source archive; the existing plugin ID remains `mluva.dictation`. Plugin-manager installations require explicit native-app setup from the same checkout, including after updates.

Automatic insertion still requires a usable captured accessibility target. Terminals without one remain copy-only. The existing marketplace listing needs maintainer migration from the retired repository; this release does not claim that listing is already repaired.

## 1.5.2 — 2026-09-23

- Fixed clipped conversation controls in narrow tiled windows, including 360-pixel tiles at 2× scaling. Hidden settings and meeting pages no longer force the conversation wider than its window.
- Compact windows keep recording status above the buttons, use accessible icons for Continue recording and final-rewrite cancellation, and give rewrite actions room to reflow. Long feedback wraps without widening the composer.
- Preserved the text-labelled controls in wide windows and verified empty, rewriting, recording, Live draft and finalization layouts. The app and bundled widget remain one matching release package.

## 1.5.1 — 2026-09-23

- The native app and Omarchy widget now share one repository, release version and source archive. The combined installer uses the bundled widget without fetching a second repository.
- Clean legacy Git widget installs migrate with a backup. Edited or unmanaged widgets are preserved for manual reconciliation; `--app-only` continues to leave them alone.
- Widget upgrades load new QML entry-point paths and rescan the shell, avoiding a desktop-shell restart. Failed shell integration restores the previous widget files.
- Removed the separate plugin export workflow. Use the main Mluva installer for both app and widget updates.

## 1.5.0 — 2026-09-23

- Added **Rename**, **Merge with…** and **Delete…** directly to each conversation's sidebar menu.
- Made conversation titles editable with a click. Enter or the checkmark saves; Escape or Cancel discards the rename. Manual titles take precedence over automatic titles without disturbing document edits or unsent prompts.
- Added searchable conversation merging. The destination keeps its title, working text and prompt drafts are combined, and original recordings plus saved rewrites remain recoverable in History and exports.
- Added confirmation before merging or deleting. Deletion covers the whole combined conversation and retained recordings; active recording, rewriting, recovery and Incognito prevent sidebar merge/delete operations.

The compatible Omarchy widget remains version 0.5.0. This release changes the native app; existing settings and conversations are preserved.

## 1.4.0 — 2026-09-22

- Added **Continue recording** in the app and **Continue** in the finished Omarchy widget. New speech appends to the same conversation, with the previous text visible throughout. History shows one combined conversation and keeps individual raw recordings available for recovery.
- Added three Live rewrite modes: **Off**, **Once** for one recording, and **Continuous** across recordings. Existing enabled installations retain Continuous behavior.
- Added rewrite thinking levels. Codex choices follow the selected model's catalog; compatible providers use advertised choices or explicit overrides, with a provider-default option.
- Fixed the completed widget's dismissal countdown being held by inherited keyboard focus. Deliberate interaction, hovering, menus and active rewrites still pause it.

The matching Omarchy widget is version 0.5.0. Update the app and widget together to use Continue.

## 1.3.0 — 2026-09-21

- Fixed desktop startup when a legacy managed credential profile references a retired 1Password item. Enabled local credential snapshots now take precedence and load only the supported speech token; existing process credentials and installations without snapshots keep their existing paths.
- Updated the app introduction with Daniel's narration and inline GitHub playback.

The matching Omarchy widget remains version 0.4.0. This release retains the security fixes from 1.2.1.

## 1.2.1 — 2026-09-21

- Restricted native Codex rewrites to text-only sessions without tools, inherited instructions or integrations. Unsupported isolation capabilities fail closed; existing Codex sign-in is preserved. Setup now installs Bubblewrap for masking global instruction files.
- Moved Incognito dictation, meeting and batch-preview audio into private memory-backed storage, with cleanup after app exit or a crash and no disk fallback. Operating-system swap and crash dumps remain outside Mluva's control.
- Prevented ElevenLabs uploads from following redirects that could disclose credentials or recordings.
- Made scratchpad, settings and personalization files private before content is written, with atomic replacement and owner-only application data directories.
- Rebuilt the local Mermaid renderer with patched DOMPurify and lodash-es dependencies, a locked build, checksum, component inventory and license notices.

This source release also includes the changes prepared for 1.2.0 below. The matching Omarchy widget remains version 0.4.0. Native Codex isolation was verified with Codex 0.155.1; older unsupported protocols fail closed.

## 1.2.0 — 2026-09-18

- Introduced the final Mluva identity: a glossy red mark beside the Mluva wordmark with its soft M. The launcher tile, GNOME panel icon, README, site and documentation use it. The complete asset set, with three lockup ratios, marks, icon PNGs and a favicon `.ico`, lives in [docs/brand](docs/brand/README.md) and regenerates from committed sources.
- Made every prompt editable through Settings → Prompts and readable override files in `~/.config/mluva/prompts/`, with Ctrl+P deep links, staged restore, invalid-file fallback and external-edit conflict detection. Custom and saved-style text remains a lossless recovery baseline. A recording keeps its prompt set; saved changes apply to the next recording.
- Stabilized Live dictation: new words appear immediately at full opacity, a fresh recording starts at the top, the Live draft pane is present from startup, and deliberate edits survive restarts within the same capture. The recording light moves between fixed circular endpoints with fluid deformation between them.
- Refined the workspace: one JetBrains Mono typeface, full-window provider setup and settings, wider collapsible Live panes, a translucent command list with visible shortcuts, and recorder updates that fade only changed words and keep large corrections visible without reversing automatic scrolling.
- Unified Live templates into single declarations and centralized rewrite provider and model policy; automatic titles run in a separate bounded queue with the same privacy, manual-naming and deletion gates. Prompt identities, defaults and generated prompts are preserved.
- Trimmed the test suite to 451 focused cases and documented when a test earns its place.

The matching Omarchy widget remains version 0.4.0.

## 1.1.0 — 2026-09-11

- Enable, pause and change Live rewrite templates while dictating. Grilling is the default for new preferences, with unanswered questions pinned above notes that grow from supplied intent, constraints, preferences and technologies. Existing template choices are preserved and Live remains opt-in.
- Render Mermaid sketches locally in live and saved drafts, retaining exact Markdown for editing, copying and export. Incomplete, invalid or unsupported diagrams remain readable source. The installer now includes WebKitGTK 6.0.
- Give the floating recorder bottom-left, bottom-center and bottom-right presets, a bare light/timer header and a smoother inner/outer recording pulse. Match the app's monospace font to the widget, hide history by default and reduce visual chrome.
- Browse Live and saved conversations without incoming speech stealing selection. Add compact weekday/day/month dates, a 12/24-hour preference and Ctrl+P access to every settings row.
- Preserve manual edits across Live changes, cancel paused requests and save a paused draft as not reconciled without automatic copying. Batch speech previews retain audio captured before Live was enabled and make no preview requests while Live is off.
- Made Omarchy the primary platform, reflecting daily end-to-end use; Fedora GNOME compatibility remains available but has not been tested in recent releases.
- Added one setup command for desktop dependencies, the native app and the Omarchy plugin, plus a copyable installation prompt for agents.
- Focused the maintained source tree on Linux and simplified user and contributor documentation.

The matching Omarchy widget is version 0.4.0. See the [verification report](docs/verification/fluid-workspace.md) for reproducible checks and remaining live-desktop/provider limits.

## 1.0.0 — 2026-09-10

- Established Mluva as the sole product identity across source, packages, commands, desktop integrations and storage. Existing installations migrate with ownership checks, private backups and rollback. Desktop permissions may need approval again; see the [upgrade guide](docs/identity-migration.md).
- Made speech and rewrite selection easier to configure, with provider availability, model discovery, connection guidance and progressive endpoint settings.
- Made Live rewrite respond to useful committed speech sooner, retained one compact template control, and kept recording motion and the Live panels steady. Actual response time still depends on the provider and model.
- Added a searchable Ctrl+P command panel and subtle Markdown presentation while preserving editable source, copy, save and follow-up behavior.
- Published the finished 55-second launch film, browser playback with captions, and a clearer repository homepage and installation path.
- Simplified command ownership and contributor navigation, shared local HTTP test fixtures, and added focused checks without removing test coverage.

Published as a Linux source release with a per-user installer. See the current [platform and feature status](docs/feature-maturity.md).

## 0.3.0 — 2026-09-09

- Made original documents and completed rewrites editable, with compact Copy and Save icons, Ctrl+S, and a separate raw recognition record for recovery. Saved edits participate in follow-ups, search and export.
- Enabled automatic copying after completed dictation and rewriting by default. Copy behavior, action visibility, scrolling and the four-second Omarchy review timeout are configurable in Settings and the JSON dotfile.
- Added smooth following with advance room for new text and preservation of manual reading position, plus full-height editable documents and responsive live draft columns.
- Added independent provider choices: native Codex app-server or LiteLLM-compatible rewriting; ElevenLabs Scribe, local Voxtype/Whisper, or LiteLLM-compatible speech recognition. Model and endpoint settings use environment references for secrets.
- Added opt-in Live rewrite with task-spec, structured-note, polish and custom templates. Drafts show missing information while speaking, preserve concurrent manual edits, and save one final version at Stop. Batch speech providers offer provisional chunks before full-audio finalization.
- Verified local Voxtype against public sample audio and transports against controlled HTTP providers. New provider choices and live rewrite remain Experimental pending model-quality and live desktop acceptance; cloud accounts were not each exercised.

## 0.2.0 — 2026-09-08

- Added persistent Codex model and optional Fast mode choices for rewrites in the main workspace and Omarchy widget, using the installed app-server's model catalog. Capture cleanup and automatic titles keep their existing model settings.
- Rewrites request low reasoning when the selected model supports it and display elapsed time to first text. Fast mode discloses increased credit usage; no general latency improvement is claimed.
- Preserved the picker model when its choices are unchanged, avoiding an invalid-object notification during selection changes. Failed settings saves restore the previous choice, unavailable tiers fail explicitly, and failed catalog loads can be retried.
- Replaced outlined scrollbar tracks with transparent tracks and narrow solid thumbs in light and dark appearances.

## 0.1.1 — 2026-09-08

- Expanded the centered Omarchy preview to five lines, with eased scrolling, advance room near a line ending, and stable wrapping across the bounded text limit.
- Unified translucent main-window surfaces, flat controls, symbolic icons and aligned history/conversation layouts. Live dictation updates preserve the text buffer and respect manual scrolling.

## 0.1.0 — 2026-09-07

- Added a compact conversation workspace with proportional typography, lightly translucent surfaces, searchable history and streaming rewrites. Omarchy colors update with the desktop theme.
- Added automatic titles for new dictations and pasted conversations, with local fallback labels, protection for manual renames and an Incognito cancellation boundary.
- Added an eight-second countdown to Omarchy's completed-note review controls, with pauses for pointer, keyboard, menus and rewriting.
- Replaced the app icon and repository presentation with a shared voice-signal identity, current screenshots and a shorter installation and feature guide.

## Initial Linux implementation — 2026-08-21

- Added a native GTK 4 and Libadwaita client initially accepted on Fedora 44, GNOME Shell 50, and Wayland.
- Added portal-approved global recording with F9 by default, configurable F1–F24 alternatives, and a separately approved cancellation shortcut without reserving Right Alt or AltGr.
- Added Dictation, reviewed Command editing, persistent Notes, explicit microphone-plus-system-audio Meeting capture, History, Incognito, retention controls, dictionary replacements, snippets, vocabulary suggestions, and saved styles.
- Added ElevenLabs Scribe v2 realtime recognition with controlled batch fallback and optional faithful cleanup through a locally authenticated Codex app-server.
- Added exact-target AT-SPI restoration, native Unicode insertion, clipboard-first recovery, and an optional narrowly scoped keyboard helper for targets without an editable accessibility interface.
- Added an in-window live recording surface and an optional display-only GNOME Shell bottom bar that disappears at every terminal capture state.
- Added transactional installation with rollback, guarded uninstallation, compatibility aliases for earlier command names, owner-only local state, privacy-safe diagnostics, and recovery paths that do not repeat recognition or delivery implicitly.
- Added one generated feature-maturity registry shared by the Linux UI and public description. The initial verified set covered recording, setup, History and custom styles; automatic paste remained Experimental.
