# Transcript: Hindi and English voice-to-text for Android and Windows

**Status: usable, unfinished.** Works today: recording, importing MP3, M4A and WAV,
offline transcription, audio playback that follows the text, and saved transcripts that
can be searched, corrected, renamed, deleted, and saved or shared as text, subtitles or
Word files. Hindi can be shown in Devanagari or Roman letters. Not built yet: installers,
store release, and the items below marked *(planned)*.

## Build and run

Needs Flutter 3.50.4, plus the Android SDK (for Android) or Visual Studio with
"Desktop development with C++" (for Windows; can only be built on Windows).

```sh
git clone --recurse-submodules https://github.com/Girish-parmar/transcript
cd transcript
flutter pub get
flutter test
flutter run                      # on a connected phone or Windows PC
flutter build apk --release      # Android
flutter build windows --release  # Windows
```

If you already cloned without submodules: `git submodule update --init`.
Every push also builds both apps on GitHub: open the run under **Actions** and
download `transcript-android` or `transcript-windows`.

The app turns speech, recorded live or imported from a file, into an editable
transcript. It supports Hindi and English only.

## 1. Main decisions

| Area | Choice | Why |
|---|---|---|
| App framework | Flutter (Dart) | One codebase builds both the Android and the Windows app |
| Speech engine | whisper.cpp, running on the device | Handles Hindi and English in one model, gives timestamps, has no per-minute cost, and keeps audio private |
| Server | None in version 1 | Works offline once a model is downloaded; no accounts or hosting |
| Local storage | SQLite (`drift`) | Searchable transcript history on both platforms |
| State and navigation | Riverpod, go_router | Keeps screens separate from recording and transcription logic |

**Trade-off:** speed and accuracy depend on the user's device. Hindi needs a
much larger model than English, which may be slow on phones. The
engine sits behind an interface (`TranscriptionEngine`), so a cloud engine can
be added later without changing the screens.

## 2. Features

**Version 1** (this is the target; see the status above for what works today)
- Record from the microphone: start, pause, resume, stop
- Import audio: MP3, WAV, M4A
- Language choice: Hindi, English, or Auto (chooses between those two only)
- Transcript with timestamps; tap a line to play that part of the audio
- Hindi shown in Devanagari (नमस्ते) or Roman letters (namaste), chosen by the user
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
side by side. Accepting drag-and-drop files is *(planned)*.

## 4. How it works (target)

```text
Microphone ──┐
             ├─> Convert to 16 kHz mono ─> Detect speech, ─> Choose language ─> whisper.cpp
Audio file ──┘                             skip silence      (hi or en)            │
                                                                                   v
              Export / Share <── View and edit <── SQLite <── Text + timestamps
```

- Transcription runs off the UI thread, so the app stays responsive.
- Detecting speech and skipping silence are *(planned)*.
- **Auto language:** Whisper knows many languages. The app compares only its
  Hindi and English scores and forces the winner, so no third language is chosen.
- Audio is saved before transcription starts. If transcription is cancelled or the app
  closes, it can be started again. Text is saved when the whole file is done.
- On Android, a foreground service with a notification keeps recording and long
  transcriptions running when the screen is off.

## 5. Project folders

```text
transcript/
├── lib/                          Shared app code (Android + Windows)
│   ├── main.dart                 Entry point
│   ├── app/                      Routes and theme
│   ├── features/
│   │   ├── onboarding/           First-run setup
│   │   ├── library/              Home list
│   │   ├── recorder/             Microphone recording
│   │   ├── importer/             File picker, sample clips
│   │   ├── transcription/        Runs the engine, progress, cancel
│   │   ├── player/               Audio playback
│   │   ├── transcript/           Transcript view and editing
│   │   ├── settings/             Preferences and model management
│   │   └── export/               TXT, SRT and Word files, saving and sharing
│   ├── data/
│   │   ├── models/               Model list, download, checksum check
│   │   ├── text/                 Hindi in Roman letters
│   │   └── database/             Tables, saved recordings, crash recovery
│   ├── platform/                 Keeps Android work running in the background
│   └── l10n/                     app_en.arb, app_hi.arb
├── packages/
│   ├── whisper_engine/           whisper.cpp + Dart bindings (FFI)
│   │   ├── src/                  Small C API over whisper.cpp
│   │   └── third_party/          whisper.cpp v1.9.6 (git submodule)
│   └── audio_decoder/            MP3, M4A, WAV to 16 kHz mono audio
├── android/                      Android project
├── windows/                      Windows project
├── assets/samples/               Sample clips and their licences
├── docs/                         Engine test results
├── test/                         Unit and screen tests
├── integration_test/             Whole-app test on a device
├── tool/engine_test/             Accuracy and speed test
└── .github/workflows/            Automatic tests, Android and Windows builds
```

Each feature folder has `ui/` (screens) and `logic/` (state) as needed.

The engine is compiled once per CPU type and the fastest version the device
supports is chosen at startup. One build would be slow on new devices or crash on
old ones.

## 6. Database

| Table | Fields |
|---|---|
| `recordings` | id, title, audio_file, source, status, created_at, duration_ms, language, model, time_taken_ms, edited |
| `segments` | id, recording_id, start_ms, end_ms, content, roman |

`status` is one of recording, pending, running, done, failed. After changing a table
in `lib/data/database/database.dart`, raise `schemaVersion`, add the upgrade step, and run
`dart run build_runner build`.

The audio is kept next to the database in the app's private folder. Recordings are
16 kHz mono WAV, about 115 MB per hour, so a crash loses little or nothing: an
unfinished file is repaired at the next start. Imported files are copied. Android
cloud backup is switched off so recordings stay on the device. Preferences are stored
separately as key-value settings.

## 7. Speech models

Downloaded on first run, not packed into the installer.

| Option | Model | Download | Use |
|---|---|---|---|
| Fast | base (q8_0) | 82 MB | English only |
| Balanced | small (q8_0) | 264 MB | Better English; weak in Hindi |
| Accurate (default) | large-v3-turbo (q8_0) | 874 MB | Hindi, mixed speech, best English |

Only the large model is usable for Hindi and mixed speech. Its speed on real phones
still has to be measured. Results: [docs/ENGINE_TEST.md](docs/ENGINE_TEST.md).

Only multilingual models are used; the `.en` versions cannot transcribe Hindi.

## 8. Permissions and packaging

| | Android | Windows |
|---|---|---|
| Permissions | Microphone, notifications, foreground service, internet (model download) | Microphone, internet (model download) |
| Output | APK for testing, AAB for Google Play | MSIX or EXE installer |
| Signing | Upload key | Code-signing certificate, to reduce SmartScreen warnings |

**Android signing key.** Android only accepts an update signed with the same key as the
installed app. The key is not in this repository. GitHub builds read it from two
repository secrets, `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD`. Without
them, a build uses a throwaway key and cannot update an installed app. Keep a private
backup: if the key is lost, users must uninstall the app, and lose their recordings, to
get a new version. To sign on your own computer, set `ANDROID_KEYSTORE_FILE` and
`ANDROID_KEYSTORE_PASSWORD` before `flutter build apk --release`.

## 9. Build order

1. **Engine test:** accuracy measured on public recordings. Speed on a real phone
   and PC is still to be measured.
2. **Core app:** record, import, transcribe, save, view.
3. **Editing and export:** done.
4. **Polish:** setup flow, Hindi interface, Windows layout, error handling.
5. **Release:** signing, installers, store listing, privacy policy.

## 10. Decisions

- Speech-to-text runs offline on the device; there is no cloud engine in version 1.
- Mixed Hindi-English speech is common, so models are judged on it too.
- Devanagari is the default for Hindi, with Roman letters as an option. The text is stored
  as transcribed and converted when shown, by rules and word lists in `lib/data/text/`.
  Add missing words to `roman_words.dart`.
