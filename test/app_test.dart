import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_decoder/audio_decoder.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcript/app/app.dart';
import 'package:transcript/app/format.dart';
import 'package:transcript/data/database/database.dart';
import 'package:transcript/data/database/recording_repository.dart';
import 'package:transcript/data/models/model_controller.dart';
import 'package:transcript/data/models/model_store.dart';
import 'package:transcript/data/models/speech_model.dart';
import 'package:transcript/features/importer/logic/audio_source.dart';
import 'package:transcript/features/recorder/logic/voice_recorder.dart';
import 'package:transcript/features/settings/logic/settings.dart';
import 'package:transcript/features/transcript/ui/transcript_screen.dart';
import 'package:transcript/features/transcription/logic/transcription_controller.dart';
import 'package:transcript/platform/background_work.dart';
import 'package:whisper_engine/whisper_engine.dart';

class FakeEngine implements TranscriptionEngine {
  Completer<TranscriptionResult>? running;

  @override
  Future<TranscriptionResult> transcribe(
    Float32List samples, {
    required LanguageChoice language,
    void Function(double progress)? onProgress,
  }) {
    onProgress?.call(0.4);
    return (running = Completer()).future;
  }

  @override
  void cancel() => running?.completeError(const TranscriptionCancelled());

  @override
  Future<void> dispose() async {}
}

const result = TranscriptionResult(
  language: SpokenLanguage.hindi,
  segments: [
    TranscriptSegment(
      start: Duration(seconds: 65),
      end: Duration(seconds: 67),
      text: 'नमस्ते दुनिया',
    ),
  ],
);

class FakeRecorder implements VoiceRecorder {
  bool allowed = true;
  bool broken = false;
  String? path;
  final _states = StreamController<MicrophoneState>.broadcast();

  @override
  Future<bool> hasPermission() async => allowed;

  @override
  Future<void> start(String path) async {
    if (broken) throw Exception('no microphone');
    this.path = path;
    // Like Android: sound is written, but the header only on stop.
    File(path).writeAsBytesSync([...Uint8List(44), 0, 64, 0, 64]);
  }

  void report(MicrophoneState state) => _states.add(state);

  @override
  Future<void> pause() async => report(MicrophoneState.paused);

  @override
  Future<void> resume() async => report(MicrophoneState.recording);

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}

  @override
  Stream<MicrophoneState> get states => _states.stream;

  @override
  Stream<double> get levels => const Stream.empty();
}

class FakeBackground implements BackgroundWork {
  final log = <String>[];

  @override
  Future<void> startRecording(String notification) async => log.add('record');

  @override
  Future<void> startTranscribing(String notification) async =>
      log.add('transcribe');

  @override
  Future<void> stop() async => log.add('stop');
}

void main() {
  late Directory directory;
  late FakeEngine engine;
  late FakeRecorder recorder;
  late FakeBackground background;
  late AppDatabase database;
  late RecordingRepository repository;
  AudioDecodeException? decodeError;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('app');
    engine = FakeEngine();
    recorder = FakeRecorder();
    background = FakeBackground();
    database = AppDatabase(NativeDatabase.memory());
    repository = RecordingRepository(
      database,
      Directory('${directory.path}/audio'),
    );
    decodeError = null;
  });
  tearDown(() async {
    await database.close();
    directory.deleteSync(recursive: true);
  });

  // Files and the database need real time, which widget tests otherwise freeze.
  // The progress bar animates forever, so pumpAndSettle cannot be used either.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> start(
    WidgetTester tester, {
    bool setupDone = true,
    bool modelReady = true,
    String locale = 'en',
    Size size = const Size(400, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      'setupDone': setupDone,
      'locale': locale,
    });
    final store = ModelStore(directory);
    if (modelReady) {
      store.fileFor(SpeechModel.accurate).writeAsStringSync('model');
    }
    final picked = File('${directory.path}/picked.mp3')
      ..writeAsStringSync('mp3');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelStoreProvider.overrideWithValue(store),
          recordingRepositoryProvider.overrideWithValue(repository),
          preferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          engineLoaderProvider.overrideWithValue((_) async => engine),
          audioDecoderProvider.overrideWithValue((_) async {
            if (decodeError case final error?) throw error;
            return Float32List(16000 * 5);
          }),
          audioPickerProvider.overrideWithValue(
            () async => (name: 'talk.mp3', path: picked.path),
          ),
          voiceRecorderProvider.overrideWithValue(() => recorder),
          backgroundWorkProvider.overrideWithValue(background),
        ],
        child: const TranscriptApp(),
      ),
    );
    await settle(tester);
    // Ends the database's listeners before the test finishes.
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 1));
    });
  }

  Future<List<Recording>> saved(WidgetTester tester) async =>
      (await tester.runAsync(() => repository.watchAll().first))!;

  testWidgets('setup needs a model before continuing', (tester) async {
    await start(tester, setupDone: false, modelReady: false);
    expect(find.text('Welcome'), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Continue');
    await tester.scrollUntilVisible(button, 100);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
  });

  testWidgets('setup continues to home', (tester) async {
    await start(tester, setupDone: false);
    final button = find.widgetWithText(FilledButton, 'Continue');
    await tester.scrollUntilVisible(button, 100);
    await tap(tester, button);
    expect(find.text('No transcripts yet'), findsOneWidget);
  });

  testWidgets('import goes through progress to a saved transcript', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('Import audio'));
    expect(find.text('Transcribing'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);

    engine.running!.complete(result);
    await settle(tester);
    expect(find.byType(TranscriptScreen), findsOneWidget);
    expect(find.text('नमस्ते दुनिया'), findsOneWidget);
    expect(find.text('1:05'), findsOneWidget);
    expect(find.textContaining('5.0 s of audio'), findsOneWidget);
    expect(background.log, ['transcribe', 'stop']);

    await tester.pageBack();
    await settle(tester);
    expect(find.text('talk.mp3'), findsOneWidget);
    expect((await saved(tester)).single.status, RecordingStatus.done);
  });

  testWidgets('cancelling keeps the audio, which can be transcribed later', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('Import audio'));
    await tap(tester, find.text('Cancel'));
    expect(find.textContaining('Not transcribed'), findsOneWidget);

    await tap(tester, find.text('talk.mp3'));
    await tap(tester, find.text('Transcribe'));
    engine.running!.complete(result);
    await settle(tester);
    expect(find.text('नमस्ते दुनिया'), findsOneWidget);
  });

  testWidgets('a failed repeat keeps the earlier transcript', (tester) async {
    await start(tester);
    await tap(tester, find.text('Import audio'));
    engine.running!.complete(result);
    await settle(tester);
    await tap(tester, find.byIcon(Icons.adaptive.more));
    await tap(tester, find.text('Transcribe again'));
    engine.running!.completeError(const TranscriptionException('no'));
    await settle(tester);
    expect(find.text('The audio could not be transcribed.'), findsOneWidget);
    expect(find.text('नमस्ते दुनिया'), findsOneWidget);
  });

  testWidgets('explains and drops an unsupported file', (tester) async {
    decodeError = const AudioDecodeException(AudioDecodeFailure.unsupported);
    await start(tester);
    await tap(tester, find.text('Import audio'));
    expect(find.textContaining('could not be read'), findsOneWidget);
    expect(await saved(tester), isEmpty);
  });

  testWidgets('keeps the file when Windows lacks media support', (
    tester,
  ) async {
    decodeError = const AudioDecodeException(
      AudioDecodeFailure.noMediaComponents,
    );
    await start(tester);
    await tap(tester, find.text('Import audio'));
    expect(find.textContaining('Media Feature Pack'), findsOneWidget);
    expect(await saved(tester), hasLength(1));
  });

  testWidgets('audio is saved even when the model is missing', (tester) async {
    await start(tester, modelReady: false);
    await tap(tester, find.text('Import audio'));
    expect(find.text('Speech model'), findsOneWidget);
    expect((await saved(tester)).single.status, RecordingStatus.pending);
  });

  testWidgets('records, pauses, resumes and transcribes', (tester) async {
    await start(tester);
    await tap(tester, find.text('Record'));
    await tap(tester, find.text('Start recording'));
    expect(find.text('Recording'), findsOneWidget);
    expect(await saved(tester), isEmpty);
    await tap(tester, find.text('Pause'));
    expect(find.text('Paused'), findsOneWidget);
    await tap(tester, find.text('Resume'));
    expect(find.text('Recording'), findsOneWidget);

    await tap(tester, find.text('Stop and transcribe'));
    expect(background.log, ['record', 'stop', 'transcribe']);
    engine.running!.complete(result);
    await settle(tester);
    expect(find.text('नमस्ते दुनिया'), findsOneWidget);

    final recording = (await saved(tester)).single;
    expect(recording.source, RecordingSource.microphone);
    expect(readWav(File(recorder.path!).readAsBytesSync()), [0.5, 0.5]);
  });

  testWidgets('a phone call pauses instead of losing the recording', (
    tester,
  ) async {
    await start(tester);
    await tap(tester, find.text('Record'));
    await tap(tester, find.text('Start recording'));
    recorder.report(MicrophoneState.stopped);
    await settle(tester);
    expect(find.text('Paused'), findsOneWidget);
    await tap(tester, find.text('Stop and transcribe'));
    expect(await saved(tester), hasLength(1));
  });

  testWidgets('leaving while recording asks first', (tester) async {
    await start(tester);
    await tap(tester, find.text('Record'));
    await tap(tester, find.text('Start recording'));
    await tester.pageBack();
    await settle(tester);
    await tap(tester, find.text('Keep recording'));
    expect(find.text('Recording'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    await tap(tester, find.text('Discard'));
    expect(find.text('No transcripts yet'), findsOneWidget);
    expect(File(recorder.path!).existsSync(), isFalse);
  });

  testWidgets('explains a refused or missing microphone', (tester) async {
    recorder.allowed = false;
    await start(tester);
    await tap(tester, find.text('Record'));
    await tap(tester, find.text('Start recording'));
    expect(find.textContaining('not allowed'), findsOneWidget);
    recorder
      ..allowed = true
      ..broken = true;
    await tap(tester, find.text('Start recording'));
    expect(find.textContaining('could not be used'), findsOneWidget);
    expect(background.log, ['record', 'stop']);
    expect(await saved(tester), isEmpty);
  });

  testWidgets('renames and deletes', (tester) async {
    await start(tester);
    await tap(tester, find.text('Import audio'));
    engine.running!.complete(result);
    await settle(tester);
    final menu = find.byIcon(Icons.adaptive.more);
    await tap(tester, menu);
    await tap(tester, find.text('Rename'));
    await tester.enterText(find.byType(TextField), 'Meeting');
    await tap(tester, find.text('Save'));
    expect(find.text('Meeting'), findsOneWidget);

    await tap(tester, menu);
    await tap(tester, find.text('Delete'));
    await tap(tester, find.widgetWithText(TextButton, 'Delete'));
    expect(find.text('No transcripts yet'), findsOneWidget);
    expect(Directory('${directory.path}/audio').listSync(), isEmpty);
  });

  testWidgets('wide windows show the list and transcript together', (
    tester,
  ) async {
    await start(tester, size: const Size(1200, 800));
    await tap(tester, find.text('Import audio'));
    engine.running!.complete(result);
    await settle(tester);
    expect(find.byType(TranscriptView), findsOneWidget);
    expect(find.text('नमस्ते दुनिया'), findsOneWidget);
    expect(find.text('Import audio'), findsOneWidget);
  });

  testWidgets('interface switches from Hindi to English', (tester) async {
    await start(tester, locale: 'hi');
    expect(find.text('रिकॉर्ड करें'), findsOneWidget);
    await tap(tester, find.byTooltip('सेटिंग'));
    await tap(tester, find.byType(DropdownButton<String>));
    await tap(tester, find.text('English').last);
    expect(find.text('Settings'), findsOneWidget);
  });

  test('timestamps', () {
    expect(formatTimestamp(const Duration(seconds: 5)), '0:05');
    expect(
      formatTimestamp(const Duration(hours: 1, minutes: 2, seconds: 5)),
      '1:02:05',
    );
  });
}
