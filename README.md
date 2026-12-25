# NotypeX

Push-to-talk dictation for macOS, in the spirit of Wispr Flow: hold a key, speak, let go, and clean text appears wherever your cursor is.

**Speak. It writes.** Bengali (বাংলা) and English, on-device by default.

## Download

Get the latest `NotypeX-x.y.z.dmg` (or `.zip`) from the [Releases](../../releases) page. It needs a Mac with Apple silicon and macOS 26 or later.

The build isn't notarized yet, so the first time you open it, right-click **NotypeX.app** → **Open**, or allow it in System Settings → Privacy & Security.

## Brand

| | |
|---|---|
| Icon | `Assets/AppIcon-1024.png`, drawn in code by `scripts/make-icon.swift`: a waveform that trails off into its echo |
| Palette | Neutrals `#FAFAF9` / `#0F0F11` · Ink `#151517` · Champagne gold `#B4842F` / `#E3BC72` (selected, live) · Green (ready) · Red (recording), defined in `UI/Brand.swift` |
| HUD | Black dictation pill with a live waveform while listening |

Previews are in `Assets/previews/`.

## Bengali

The default dictation language is Bengali. Apple's on-device `SpeechTranscriber` supports `bn_IN`, plus `mul_IN` for Bengali–English code-mixing (experimental). With the cloud engine, NotypeX sends `language=bn` so Whisper doesn't mistake short clips for Hindi. The Claude cleanup prompt never translates, and it ends Bengali sentences with "।".

## Run it

```bash
./scripts/install.sh            # build, install to /Applications, launch
```

On launch, a setup window walks you through Microphone and Accessibility permission and the 🌐 key setting, and it has a live "try it" area. The hotkey starts working as soon as you grant Accessibility; you don't need to relaunch. Reopen the window any time from the menu bar (**Setup & Permissions…**) or by opening NotypeX again from Spotlight.

Builds are ad-hoc signed, so after each reinstall macOS keeps a stale Accessibility entry. Remove NotypeX with **−** and add it again, or sign with a stable identity: `SIGN_IDENTITY="Apple Development: …" ./scripts/install.sh`.

Debug log:

```bash
/usr/bin/log stream --predicate 'subsystem == "app.echo.Echo"'
```

## Features

- **Hold to talk, release to paste** with any shortcut: a lone modifier (Fn, Right ⌥) or any combination (⌃⌥Space, F5). Record it in Settings → General.
- **Fast:** the on-device engine transcribes while you speak (text is ready ~150 ms after release), shows live text in the HUD, and keeps the model loaded.
- **Accurate:** Gemini as a speech engine writes বাংলা directly. Claude handles cleanup and বাংলা spelling.
- **Cleanup on this Mac (borrowed from Wispr Blow):** a small Qwen3.5 model (0.8B / 2B / 4B, GGUF) run by llama.cpp's `llama-server` on 127.0.0.1. Free, private, no key; about 0.3–1 s. Needs `brew install llama.cpp`. If Wispr Blow already downloaded a Qwen file, NotypeX clones it instead of downloading again. বাংলা still goes to Claude when a key is set, because small models spell it poorly.
- **Writing styles (borrowed from Wispr Blow):** As spoken, Casual, Very casual, Formal, in Settings → Cleanup. App rules can override per app.
- **Edit selected text:** select text, hold the shortcut and say how to change it. If the selection changes or the reply is incomplete, nothing is replaced.
- **Nearby text for spelling** (off by default): up to 400 characters around the cursor help spell names. Text only, no screenshots; password fields and terminals are never read.
- **Paste where I started** (off by default): returns to the field where the dictation began.
- **Groq Whisper engine:** full Whisper Large v3 or Turbo on Groq, with a free tier. For Banglish, Claude romanizes its Bengali script.
- **Models page:** every speech and cleanup model in one list, with download, delete and key status.
- **ElevenLabs Scribe v2 engine:** best published Bengali accuracy (about 8% word error rate on FLEURS, per ElevenLabs). It hears the audio itself and writes বাংলা directly, while the pill keeps showing live on-device words. Claude then cleans up and turns English words written in Bengali letters back into English.
- **Parakeet (English):** NVIDIA's Parakeet Unified English 0.6B on the Neural Engine via [FluidAudio](https://github.com/FluidInference/FluidAudio), offline, about 50 ms after release. It downloads (~0.6 GB) on first use. In tests on synthetic voices its accuracy tied with Apple's English; it's faster, but writes numbers more compactly ("23 March"). Licensed by NVIDIA Corporation under the NVIDIA Open Model License; see THIRD_PARTY_NOTICES.md.
- **Wispr Flow-style cleanup:** removes fillers (um, uh, মানে, আসলে, হুম…), stutters and false starts, and applies spoken corrections ("7, no wait, 8" → "8") without rephrasing anything else. Claude, Gemini or the local model does it fully; without either, a basic offline pass removes hesitation sounds and stutters.
- **Light and dark mode:** follows the system, or set it in Settings → General → Appearance.
- **Multi-key shortcuts:** one key, a combo (⌃⌥Space, fn Space) or several modifiers held together (⌃⌥). Pressing another key while holding a modifier shortcut cancels, so ⌥ and ⌘ shortcuts never start a dictation by accident.
- **Main window:** sidebar with Home (stats and recent), History (search, Today/Yesterday/Earlier, copy, delete), Models, Dictionary and Settings, as quiet grouped lists.
- **UI previews:** `ECHO_RENDER_PREVIEWS=/some/folder build/NotypeX.app/Contents/MacOS/NotypeX` draws every page off-screen to PNGs and quits (add `ECHO_RENDER_DARK=1` for dark mode).
- **Shortcut modes:** Hold to talk, or Press to start / stop. In Hold mode, double-tap or press Space while holding to lock hands-free. Esc cancels a recording. ⌥⇧V pastes the last dictation again.
- **Vocabulary (Dictionary):** names and terms with their "sounds like" mishearings. They're replaced exactly offline, and also sent as hints to every engine (Apple contextual strings, Scribe keyterms, Whisper prompt, Gemini) and to Claude.
- **App rules (Dictionary):** per-app cleanup on/off and style (casual chat, formal, or custom instructions), applied by Claude to the app that was in front.
- **History details:** each entry keeps what the engine heard before cleanup, the app it went into, the engine and the duration. Retention can be forever, 30, 7 or 1 day.
- **No text field?** A card shows what you said, with a Copy button (like Wispr Flow).
- **Menu bar popover:** a talk button, a বাংলা / Banglish / English switch, and recent dictations you can click to copy.

## Architecture

```
 HotkeyMonitor ──press──▶ AudioRecorder ──WAV 16k mono──▶ TranscriptionEngine ──▶ AnthropicPolisher? ──▶ TextInserter
  (Fn / R⌥ / R⌘)          (AVAudioEngine)                  ├ AppleSpeechEngine (on-device)      (optional LLM cleanup)   (paste + restore clipboard)
                               │ level                      └ OpenAICompatibleEngine (cloud)
                               ▼
                           HUD (floating pill, waveform)        AppState orchestrates · SecretStore holds API keys
```

| Layer | Choice | Why |
|---|---|---|
| App shell | Native Swift + SwiftUI `MenuBarExtra`, AppKit where needed | Starts instantly, ~30 MB RAM, full access to macOS APIs. Electron would add latency and memory for no benefit. |
| Build | SwiftPM + `scripts/build-app.sh` | Works with only the Command Line Tools installed. Move to an Xcode project once Xcode is installed (needed for notarization and Sparkle updates). |
| Hotkey | `NSEvent` flagsChanged monitors | Modifier-only push-to-talk, like Wispr's Fn key. |
| Audio | `AVAudioEngine` → 16 kHz mono WAV | Every STT engine accepts this format. |
| Local STT | Apple `SpeechAnalyzer` (default) | Free, private, offline, and runs on the M4 Neural Engine. |
| Cloud STT | ElevenLabs Scribe v2, Gemini, Groq Whisper | Best Bengali accuracy. |
| AI cleanup | Claude (`claude-haiku-5-5`), Gemini or local Qwen3.5 via llama.cpp, optional | Removes filler words, fixes punctuation and handles self-corrections. This cleanup is what makes Flow feel like Flow. |
| Insertion | Pasteboard + synthesized ⌘V, then the clipboard is restored | Works in nearly every app. |
| Secrets | Private file (`~/Library/Application Support/Echo/keys.json`, mode 600) | The Keychain would ask for your password after every update of an app without an Apple team ID. |

You can add a new engine by conforming to `TranscriptionEngine` (one method).

## Roadmap

1. **Skeleton** ✅: hotkey → record → transcribe → paste, settings, HUD
2. **Speed**: stream audio into the engine while you're still talking, so text lands about 200 ms after release; pre-warm the model
3. **Local models** ✅: Parakeet for English speech, Qwen3.5 via llama.cpp for cleanup. (Local Whisper was tried and removed: garbled Bengali, 7–40 s.)
4. **Flow features**: hands-free toggle (double-tap), personal dictionary, snippets, per-app tone (Slack casual, Mail formal) using the frontmost app's bundle ID, history window
5. **Proper Mac app**: Xcode project, launch at login, onboarding and permissions flow, signing, notarization, Sparkle auto-update
6. **Branding** ✅ name, icon, menu bar glyph, HUD. Still to do: start/stop sounds, onboarding screens, landing page

## Name and credits

This app was called Echo until version 0.10. The bundle ID (`app.echo.Echo`), data folder and source target keep the old name so permissions, settings and history carry over.

Edit Mode, nearby-text spelling, original-field paste and hold-then-lock were inspired by [Notype](https://github.com/nishant-Tiwari24/notype) (MIT), and written separately for this app. NotypeX is not affiliated with Notype.
