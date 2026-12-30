// Runs the real engine. Needs two environment variables, otherwise skipped:
//   WHISPER_ENGINE_LIBRARY  the built engine library
//   WHISPER_ENGINE_MODEL    a multilingual ggml model
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:whisper_engine/whisper_engine.dart';

void main() {
  final library = Platform.environment['WHISPER_ENGINE_LIBRARY'];
  final model = Platform.environment['WHISPER_ENGINE_MODEL'];
  final skip = library == null || model == null
      ? 'WHISPER_ENGINE_LIBRARY and WHISPER_ENGINE_MODEL are not set'
      : null;

  Float32List sample(String name) =>
      readWav(File('../../assets/samples/$name.wav').readAsBytesSync());

  group(
    'whisper.cpp',
    skip: skip,
    timeout: const Timeout(Duration(minutes: 5)),
    () {
      test('Auto chooses only between Hindi and English', () {
        final pick = DynamicLibrary.open(library!)
            .lookupFunction<
              Pointer<Utf8> Function(Float, Float),
              Pointer<Utf8> Function(double, double)
            >('we_pick_language');
        expect(pick(0.01, 0.002).toDartString(), 'hi');
        expect(pick(0.002, 0.01).toDartString(), 'en');
      });

      test(
        'transcribes English, reports progress and detects language',
        () async {
          final engine = await WhisperEngine.load(model!);
          final progress = <double>[];
          final result = await engine.transcribe(
            sample('english'),
            language: LanguageChoice.auto,
            onProgress: progress.add,
          );
          expect(result.language, SpokenLanguage.english);
          expect(
            result.segments.map((s) => s.text).join(' ').toLowerCase(),
            contains('water'),
          );
          expect(result.segments.first.end, greaterThan(Duration.zero));
          expect(progress, everyElement(inInclusiveRange(0, 1)));
          await engine.dispose();
        },
      );

      test('detects Hindi', () async {
        final engine = await WhisperEngine.load(model!);
        final detected = await engine.transcribe(
          sample('hindi'),
          language: LanguageChoice.auto,
        );
        expect(detected.language, SpokenLanguage.hindi);
        expect(detected.segments, isNotEmpty);
        await engine.dispose();
      });

      test('can be cancelled and used again', () async {
        final engine = await WhisperEngine.load(model!);
        final running = engine.transcribe(
          sample('english'),
          language: LanguageChoice.english,
        );
        final cancelled = expectLater(
          running,
          throwsA(isA<TranscriptionCancelled>()),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
        engine.cancel();
        await cancelled;
        final again = await engine.transcribe(
          sample('english'),
          language: LanguageChoice.english,
        );
        expect(again.segments, isNotEmpty);
        await engine.dispose();
      });

      test('reports a missing model', () {
        expect(
          WhisperEngine.load('does-not-exist.bin'),
          throwsA(isA<TranscriptionException>()),
        );
      });
    },
  );
}
