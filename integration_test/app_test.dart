// Opens the real app on a device, downloads the smallest speech model, and
// transcribes MP3, M4A and WAV audio, plays, edits, deletes and records.
// Needs a sound card with a microphone, which can be a virtual one.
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
import 'package:transcript/features/player/logic/playback_controller.dart';
import 'package:transcript/features/transcript/ui/transcript_line.dart';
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
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TranscriptApp)),
    );
    final repository = container.read(recordingRepositoryProvider);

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

    // The real player moves forward and can be paused.
    Future<void> playUntil(Recording recording, Duration position) async {
      final provider = playbackControllerProvider(recording.id);
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (container.read(provider).position < position) {
        final state = container.read(provider);
        if (state.failed || DateTime.now().isAfter(deadline)) {
          fail('Stuck at ${state.position}, failed: ${state.failed}');
        }
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(find.byTooltip('Play'));
    await playUntil(english, const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Pause'));
    await waitFor(find.byTooltip('Play'));

    // A correction is saved.
    await tester.tap(find.byTooltip('Edit text'));
    // In a wide window, the search field is visible too.
    final lines = find.descendant(
      of: find.byType(EditableTranscriptLine),
      matching: find.byType(TextField),
    );
    await waitFor(lines);
    await tester.enterText(lines.first, 'Corrected text');
    await tester.tap(find.text('Done'));
    await waitFor(find.byType(TranscriptLine));
    await waitFor(find.text('Corrected text'));
    expect((await repository.find(english.id))!.edited, isTrue);

    // Android's own screens are operated by tool/ci/android_test.sh. Nothing
    // can press the buttons of the Windows save window here.
    if (Platform.isAndroid) {
      for (final button in ['Save', 'Share']) {
        await tester.tap(find.byTooltip('Save or share'));
        await waitFor(find.text('Subtitles (.srt)').hitTestable());
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Subtitles (.srt)'));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text(button));
        final deadline = DateTime.now().add(const Duration(minutes: 1));
        while (find.byType(AlertDialog).evaluate().isNotEmpty &&
            DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(find.byType(AlertDialog), findsNothing, reason: button);
      }
    }
    await backHome();

    // Search finds the corrected line.
    final search = find.byType(TextField);
    await tester.ensureVisible(search);
    await tester.enterText(search, 'corrected');
    await waitFor(find.textContaining('Corrected text'));
    await tester.enterText(search, '');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(seconds: 1));
    // Taps are ignored while the list still moves with the keyboard.
    await waitFor(find.text('Hindi sample').hitTestable());

    // MP3 (stereo, 44.1 kHz) and WAV.
    await tester.tap(find.text('Hindi sample'));
    expect((await waitForTranscript(2)).durationMs, closeTo(8800, 200));
    await backHome();
    await tester.tap(find.text('Mixed sample'));
    final mixed = await waitForTranscript(3);
    expect(mixed.durationMs, closeTo(7000, 200));

    // Deleting works while the file is playing.
    await waitFor(find.byTooltip('Play'));
    await tester.tap(find.byTooltip('Play'));
    await playUntil(mixed, const Duration(milliseconds: 500));
    await tester.tap(find.byIcon(Icons.adaptive.more));
    await waitFor(find.text('Delete').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Delete'));
    await waitFor(find.widgetWithText(TextButton, 'Delete'));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    final deadline = DateTime.now().add(const Duration(seconds: 20));
    while (repository.audioFile(mixed).existsSync() &&
        DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(repository.audioFile(mixed).existsSync(), isFalse);
    expect(await repository.find(mixed.id), isNull);
    await backHome();

    // A file that is not audio.
    final broken = File(p.join(storage.path, 'broken.mp3'))
      ..writeAsStringSync('This is not audio. ' * 500);
    await expectLater(
      decodeAudioFile(broken.path),
      throwsA(isA<AudioDecodeException>()),
    );
    broken.deleteSync();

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
    final recorded = await waitForTranscript(3);
    expect(recorded.source, RecordingSource.microphone);
    expect(recorded.durationMs, inInclusiveRange(5000, 12000));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
