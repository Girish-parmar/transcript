import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcript/app/app.dart';
import 'package:transcript/data/models/model_controller.dart';
import 'package:transcript/data/models/model_store.dart';
import 'package:transcript/data/models/speech_model.dart';
import 'package:transcript/features/importer/logic/audio_source.dart';
import 'package:transcript/features/settings/logic/settings.dart';
import 'package:transcript/features/transcript/ui/transcript_screen.dart';
import 'package:transcript/features/transcription/logic/transcription_controller.dart';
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

void main() {
  late Directory directory;
  late FakeEngine engine;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('app');
    engine = FakeEngine();
  });
  tearDown(() => directory.deleteSync(recursive: true));

  Future<void> start(
    WidgetTester tester, {
    bool setupDone = true,
    bool modelReady = true,
    String locale = 'en',
    Size size = const Size(400, 800),
    Uint8List? picked,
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
      store.fileFor(SpeechModel.balanced).writeAsStringSync('model');
    }
    final wav = File('assets/samples/hindi.wav').readAsBytesSync();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          modelStoreProvider.overrideWithValue(store),
          preferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
          engineLoaderProvider.overrideWithValue((_) async => engine),
          audioPickerProvider.overrideWithValue(
            () async => (name: 'talk.wav', bytes: picked ?? wav),
          ),
        ],
        child: const TranscriptApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  // The progress bar animates forever, so pumpAndSettle cannot be used there.
  Future<void> pumpPage(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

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
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('No transcripts yet'), findsOneWidget);
  });

  testWidgets('import goes through progress to the transcript', (tester) async {
    await start(tester);
    await tester.tap(find.text('Import WAV'));
    await pumpPage(tester);
    expect(find.text('Transcribing'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);

    engine.running!.complete(result);
    await tester.pumpAndSettle();
    expect(find.byType(TranscriptScreen), findsOneWidget);
    expect(find.text('नमस्ते दुनिया'), findsOneWidget);
    expect(find.text('1:05'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('talk.wav'), findsOneWidget);
  });

  testWidgets('cancel returns home without a transcript', (tester) async {
    await start(tester);
    await tester.tap(find.text('Import WAV'));
    await pumpPage(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('No transcripts yet'), findsOneWidget);
  });

  testWidgets('explains an unsupported file', (tester) async {
    await start(tester, picked: Uint8List.fromList('ID3 mp3 data'.codeUnits));
    await tester.tap(find.text('Import WAV'));
    await pumpPage(tester);
    expect(find.textContaining('16 kHz'), findsOneWidget);
  });

  testWidgets('opens settings when the model is missing', (tester) async {
    await start(tester, modelReady: false);
    await tester.tap(find.text('Import WAV'));
    await tester.pumpAndSettle();
    expect(find.text('Speech model'), findsOneWidget);
  });

  testWidgets('record and settings screens open', (tester) async {
    await start(tester);
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    expect(find.textContaining('not available yet'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Speech model'), findsOneWidget);
  });

  testWidgets('wide windows show the list and transcript together', (
    tester,
  ) async {
    await start(tester, size: const Size(1200, 800));
    await tester.tap(find.text('Import WAV'));
    await pumpPage(tester);
    engine.running!.complete(result);
    await tester.pumpAndSettle();
    expect(find.byType(TranscriptView), findsOneWidget);
    expect(find.text('Import WAV'), findsOneWidget);
  });

  testWidgets('interface switches from Hindi to English', (tester) async {
    await start(tester, locale: 'hi');
    expect(find.text('रिकॉर्ड करें'), findsOneWidget);
    await tester.tap(find.byTooltip('सेटिंग'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English').last);
    await tester.pumpAndSettle();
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
