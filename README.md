# Echo

Push-to-talk dictation for macOS, in the spirit of Wispr Flow: hold a key, speak, let go, and clean text appears wherever your cursor is.

**Speak. It writes.** Bengali (বাংলা) and English, on-device by default.

## Download

Get the latest `Echo-x.y.z.dmg` (or `.zip`) from the [Releases](../../releases) page. It needs a Mac with Apple silicon and macOS 26 or later.

The build isn't notarized yet, so the first time you open it, right-click **Echo.app** → **Open**, or allow it in System Settings → Privacy & Security.

## Brand

| | |
|---|---|
| Icon | `Assets/AppIcon-1024.png`, drawn in code by `scripts/make-icon.swift`: a waveform that trails off into its echo |
| Palette | Cream `#FFFFEB` · Ink `#1A1A1A` · Lavender `#F0D7FF` · Teal `#034F46` (ready) · Coral `#FF6C4C` (recording), defined in `UI/Brand.swift` |
| HUD | Black dictation pill with a live waveform while listening |

Previews are in `Assets/previews/`.

## Bengali

The default dictation language is Bengali. Apple's on-device `SpeechTranscriber` supports `bn_IN`, plus `mul_IN` for Bengali–English code-mixing (experimental). With the cloud engine, Echo sends `language=bn` so Whisper doesn't mistake short clips for Hindi. The Claude cleanup prompt never translates, and it ends Bengali sentences with "।".

## Run it

```bash
./scripts/install.sh            # build, install to /Applications, launch
```

On launch, a setup window walks you through Microphone and Accessibility permission and the 🌐 key setting, and it has a live "try it" area. The hotkey starts working as soon as you grant Accessibility; you don't need to relaunch. Reopen the window any time from the menu bar (**Setup & Permissions…**) or by opening Echo again from Spotlight.

Builds are ad-hoc signed, so after each reinstall macOS keeps a stale Accessibility entry. Remove Echo with **−** and add it again, or sign with a stable identity: `SIGN_IDENTITY="Apple Development: …" ./scripts/install.sh`.

Debug log:

```bash
/usr/bin/log stream --predicate 'subsystem == "app.echo.Echo"'
```

## Features

- **Hold to talk, release to paste** with any shortcut: a lone modifier (Fn, Right ⌥) or any combination (⌃⌥Space, F5). Record it in Settings → General.
- **Fast:** the on-device engine transcribes while you speak (text is ready ~150 ms after release), shows live text in the HUD, and keeps the model loaded.
- **Accurate:** Gemini as a speech engine writes বাংলা directly; the Whisper API is also available. Claude or Gemini handles cleanup and বাংলা spelling.
- **ElevenLabs Scribe v2 engine:** best published Bengali accuracy (about 8% word error rate on FLEURS, per ElevenLabs). It hears the audio itself and writes বাংলা directly, while the pill keeps showing live on-device words. Claude then cleans up and turns English words written in Bengali letters back into English.
- **Parakeet (English):** NVIDIA's Parakeet Unified English 0.6B on the Neural Engine via [FluidAudio](https://github.com/FluidInference/FluidAudio), offline, about 50 ms after release. It downloads (~0.6 GB) on first use. In tests on synthetic voices its accuracy tied with Apple's English; it's faster, but writes numbers more compactly ("23 March"). Licensed by NVIDIA Corporation under the NVIDIA Open Model License; see THIRD_PARTY_NOTICES.md.
- **Local Whisper:** OpenAI's Whisper runs on the Neural Engine via [WhisperKit](https://github.com/argmaxinc/WhisperKit). It's offline, writes বাংলা directly, and the model downloads inside the app (Settings → Dictation). You can also point it at a WhisperKit CoreML folder you already have; whisper.cpp `.bin` files aren't compatible.
- **Wispr Flow-style cleanup:** removes fillers (um, uh, মানে, আসলে, হুম…), stutters and false starts, and applies spoken corrections ("7, no wait, 8" → "8") without rephrasing anything else. Claude does it fully; without a key, a basic offline pass removes hesitation sounds and stutters.
- **Light and dark mode:** follows the system, or set it in Settings → General → Appearance.
- **Multi-key shortcuts:** one key, a combo (⌃⌥Space, fn Space) or several modifiers held together (⌃⌥). Pressing another key while holding a modifier shortcut cancels, so ⌥ and ⌘ shortcuts never start a dictation by accident.
- **Main window:** sidebar with Home (stats: words, speed, time saved), History (search, Today/Yesterday/Earlier, copy, delete) and Settings as cards.
- **Shortcut modes:** Hold to talk, or Press to start / stop. In Hold mode, double-tap to lock hands-free. Esc cancels a recording. ⌥⇧V pastes the last dictation again.
- **Vocabulary (Personalize):** names and terms with their "sounds like" mishearings. They're replaced exactly offline, and also sent as hints to every engine (Apple contextual strings, Scribe keyterms, Whisper prompt, Gemini) and to Claude.
- **App rules (Personalize):** per-app cleanup on/off and style (casual chat, formal, or custom instructions), applied by Claude to the app that was in front.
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
| Cloud STT | Any OpenAI-compatible `/audio/transcriptions` | Groq `whisper-large-v3-turbo` (default: fast and cheap), OpenAI `gpt-4o-transcribe`, or self-hosted. |
| AI cleanup | Claude (`claude-haiku-5-5`), optional | Removes filler words, fixes punctuation and handles self-corrections. This cleanup is what makes Flow feel like Flow. |
| Insertion | Pasteboard + synthesized ⌘V, then the clipboard is restored | Works in nearly every app. |
| Secrets | Private file (`~/Library/Application Support/Echo/keys.json`, mode 600) | The Keychain would ask for your password after every update of an app without an Apple team ID. |

You can add a new engine by conforming to `TranscriptionEngine` (one method).

## Roadmap

1. **Skeleton** ✅: hotkey → record → transcribe → paste, settings, HUD
2. **Speed**: stream audio into the engine while you're still talking, so text lands about 200 ms after release; pre-warm the model
3. **WhisperKit engine**: local Whisper large-v3-turbo on CoreML (the M4 with 16 GB handles it easily); better accuracy and accents than Apple's model
4. **Flow features**: hands-free toggle (double-tap), personal dictionary, snippets, per-app tone (Slack casual, Mail formal) using the frontmost app's bundle ID, history window
5. **Proper Mac app**: Xcode project, launch at login, onboarding and permissions flow, signing, notarization, Sparkle auto-update
6. **Branding** ✅ name, icon, menu bar glyph, HUD. Still to do: start/stop sounds, onboarding screens, landing page
