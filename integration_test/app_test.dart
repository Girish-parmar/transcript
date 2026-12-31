// Opens the real app on a device, downloads the smallest speech model, and
// transcribes MP3, M4A and WAV audio. On Android it also records.
import 'dart:io';

import 'package:audio_decoder/audio_decoder.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcript/app/app.dart';
import 'package:transcript/data/database/database.dart';
import 'package:transcript/data/database/recording_repository.dart';
import 'package:transcript/data/models/model_store.dart';
import 'package:transcript/data/models/speech_model.dart';
import 'package:transcript/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('transcribes files and recordings', (tester) async {
    final storage = await getApplicationSupportDirectory();
    final store = ModelStore(Directory(p.join(storage.path, 'models')));
    if (!store.isReady(SpeechModel.fast)) {
      await store.download(SpeechModel.fast);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('setupDone', true);
    await preferences.setString('locale', 'en');
    await preferences.setString('model', SpeechModel.fast.name);

    Future<void> waitFor(Finder finder) async {
      final deadline = DateTime.now().add(const Duration(minutes: 5));
      while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(finder, findsWidgets);
    }

    await app.main();
    await waitFor(find.text('English sample'));
    final repository = ProviderScope.containerOf(
      tester.element(find.byType(TranscriptApp)),
    ).read(recordingRepositoryProvider);

    Future<Recording> waitForTranscript(int count) async {
      final deadline = DateTime.now().add(const Duration(minutes: 5));
      while (DateTime.now().isBefore(deadline)) {
        final all = await repository.watchAll().first;
        if (all.length == count && all.first.status == RecordingStatus.done) {
          await tester.pump(const Duration(seconds: 1));
          return all.first;
        }
        await tester.pump(const Duration(milliseconds: 200));
      }
      final shown = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data);
      fail('No transcript appeared. On screen: ${shown.join(' | ')}');
    }

    Future<void> backHome() async {
      if (find.byType(BackButton).evaluate().isNotEmpty) {
        await tester.pageBack();
      }
      await tester.pump(const Duration(seconds: 1));
      await waitFor(find.text('English sample').hitTestable());
    }

    // M4A, with a check of the words themselves.
    await tester.tap(find.text('English sample'));
    final english = await waitForTranscript(1);
    expect(english.durationMs, closeTo(6600, 200));
    final words = await repository.watchSegments(english.id).first;
    expect(words.map((s) => s.content).join(' '), contains('water'));
    await waitFor(find.textContaining('water'));
    await backHome();

    // MP3 (stereo, 44.1 kHz) and WAV.
    await tester.tap(find.text('Hindi sample'));
    expect((await waitForTranscript(2)).durationMs, closeTo(8800, 200));
    await backHome();
    await tester.tap(find.text('Mixed sample'));
    expect((await waitForTranscript(3)).durationMs, closeTo(7000, 200));
    await backHome();

    // A file that is not audio.
    final broken = File(p.join(storage.path, 'broken.mp3'))
      ..writeAsStringSync('This is not audio. ' * 500);
    await expectLater(
      decodeAudioFile(broken.path),
      throwsA(isA<AudioDecodeException>()),
    );
    broken.deleteSync();

    // The Windows test computers have no microphone.
    if (!Platform.isAndroid) return;
    await tester.tap(find.text('Record'));
    await waitFor(find.text('Start recording').hitTestable());
    await tester.tap(find.text('Start recording'));
    await waitFor(find.text('Pause'));
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.text('Pause'));
    await waitFor(find.text('Resume'));
    await tester.tap(find.text('Resume'));
    await waitFor(find.text('Pause'));
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.text('Stop and transcribe'));
    final recorded = await waitForTranscript(4);
    expect(recorded.source, RecordingSource.microphone);
    expect(recorded.durationMs, inInclusiveRange(5000, 12000));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
