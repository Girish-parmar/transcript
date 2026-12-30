# Transcript: Hindi and English voice-to-text for Android and Windows

Status: **proposed structure. No application code exists yet.**

The app turns speech, recorded live or imported from a file, into an editable
transcript. It supports Hindi and English only.

## 1. Main decisions

| Area | Choice | Why |
|---|---|---|
| App framework | Flutter (Dart) | One codebase builds both the Android and the Windows app |
| Speech engine | whisper.cpp, running on the device | Handles Hindi and English in one model, gives timestamps, has no per-minute cost, and keeps audio private |
| Server | None in version 1 | Works offline once a model is downloaded; no accounts or hosting |
| Local storage | SQLite (`drift`) | Searchable transcript history on both platforms |
| State management | Riverpod | Keeps screens separate from recording and transcription logic |

**Trade-off:** speed and accuracy depend on the user's device. Hindi needs a
larger model than English for good results, which is slow on low-end phones. The
engine sits behind an interface (`TranscriptionEngine`), so a cloud engine can
be added later without changing the screens.

## 2. Features

**Version 1**
- Record from the microphone: start, pause, resume, stop
- Import audio: MP3, WAV, M4A
- Language choice: Hindi, English, or Auto (chooses between those two only)
- Transcript with timestamps; tap a line to play that part of the audio
- Edit, search, rename and delete transcripts
- Copy, share, and export as TXT, SRT or DOCX
- Download and delete speech models
- App interface in Hindi and English

**Later**
- Live text while speaking
- Speaker names ("Speaker 1", "Speaker 2")
- Hindi-to-English translation
- Optional cloud engine, sync between phone and PC

## 3. Screens

| Screen | Contents |
|---|---|
| Setup (first run) | Interface language, model choice and download |
| Home | Transcript list, search, Record and Import buttons |
| Record | Timer, sound level, language choice, pause/stop |
| Progress | Percentage complete, cancel |
| Transcript | Audio player, timestamped text, edit, copy, export |
| Settings | Models, default language, theme, storage used |

Android uses single-column pages. Windows shows the list and the open transcript
side by side, and also accepts drag-and-drop files.

## 4. How it works

```text
Microphone ──┐
             ├─> Convert to 16 kHz mono ─> Detect speech, ─> Choose language ─> whisper.cpp
Audio file ──┘                             skip silence      (hi or en)            │
                                                                                   v
              Export / Share <── View and edit <── SQLite <── Text + timestamps
```

- Transcription runs off the UI thread, so the app stays responsive.
- **Auto language:** Whisper knows many languages. The app compares only its
  Hindi and English scores and forces the winner, so no third language is chosen.
- Text is saved segment by segment, so closing the app does not lose finished work.
- On Android, a foreground service with a notification keeps recording and long
  transcriptions running when the screen is off.

## 5. Project folders

```text
transcript/
├── lib/                          Shared app code (Android + Windows)
│   ├── main.dart                 Entry point
│   ├── app/                      Routes, theme, startup
│   ├── core/                     Errors, logging, file paths, permissions
│   ├── features/
│   │   ├── onboarding/           First-run setup
│   │   ├── library/              Home list and search
│   │   ├── recorder/             Microphone recording
│   │   ├── importer/             File picker, drag-and-drop
│   │   ├── transcription/        Job queue, progress, language choice
│   │   ├── transcript/           Viewer, editor, audio playback
│   │   ├── export/               TXT, SRT, DOCX
│   │   └── settings/             Preferences and model management
│   ├── data/
│   │   ├── database/             Tables and migrations
│   │   ├── repositories/         Read/write access used by features
│   │   └── models/               Model list, download, checksum check
│   └── l10n/                     app_en.arb, app_hi.arb
├── packages/
│   ├── whisper_engine/           whisper.cpp + Dart bindings (FFI)
│   └── audio_decoder/            Media file to 16 kHz mono audio
│       ├── android/              Uses Android MediaCodec
│       └── windows/              Uses Windows Media Foundation
├── android/                      Android project, permissions, service
├── windows/                      Windows project and installer settings
├── assets/                       Icons and a Devanagari font
├── test/                         Unit and screen tests
├── integration_test/             Full-flow tests on real devices
├── test_audio/                   Short Hindi, English and mixed samples
└── .github/workflows/            Automatic tests, APK/AAB and Windows builds
```

Each feature folder has `ui/` (screens), `logic/` (state) and, where needed,
`domain/` (rules and interfaces).

## 6. Database

| Table | Fields |
|---|---|
| `recordings` | id, title, audio_path, duration_ms, source (mic/file), created_at |
| `transcripts` | id, recording_id, language (hi/en), model, status, created_at |
| `segments` | id, transcript_id, start_ms, end_ms, text, edited_text |

`status` is one of queued, running, done, failed, cancelled. Preferences are
stored separately as key-value settings.

## 7. Speech models

Downloaded on first run, not packed into the installer. Sizes are approximate.

| Option | Model | Download | Intended for |
|---|---|---|---|
| Fast | base | 140 MB | Clear English, older phones |
| Balanced | small | 470 MB | Most phones |
| Accurate | large-v3-turbo, compressed (q5) | 550 MB | Hindi, PCs, high-end phones |

Only multilingual models are used; the `.en` versions cannot transcribe Hindi.
The recommended default per device must be set by measuring in phase 1.

## 8. Permissions and packaging

| | Android | Windows |
|---|---|---|
| Permissions | Microphone, notifications, foreground service, internet (model download) | Microphone, internet (model download) |
| Output | APK for testing, AAB for Google Play | MSIX or EXE installer |
| Signing | Upload key | Code-signing certificate, to reduce SmartScreen warnings |

## 9. Build order

1. **Engine test:** transcribe sample Hindi and English files on a real phone and
   PC; measure speed and accuracy. Confirms or changes the engine choice.
2. **Core app:** record, import, transcribe, save, view.
3. **Editing and export:** edit, playback sync, search, TXT/SRT/DOCX.
4. **Polish:** setup flow, Hindi interface, Windows layout, error handling.
5. **Release:** signing, installers, store listing, privacy policy.

## 10. Open questions

1. **Offline or cloud?** This plan assumes offline. Cloud would be faster on weak
   phones, but needs internet, costs money per use, and sends audio to a provider.
2. **Mixed Hindi and English in one sentence (Hinglish)?** Whisper handles this
   less reliably than a single language, so it needs its own tests.
3. **Hindi script:** Devanagari (नमस्ते) is assumed. Roman script ("namaste")
   would need an extra conversion step.
