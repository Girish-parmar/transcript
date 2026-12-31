// Decodes real files. Needs AUDIO_DECODER_LIBRARY, the built decoder library.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:audio_decoder/audio_decoder.dart';
import 'package:flutter_test/flutter_test.dart';

const _samples = '../../assets/samples';
const _originals = '../whisper_engine/test/data';

/// Similarity from 0 to 1, at the best of the small delays codecs add.
double similarity(Float32List a, Float32List b) {
  var best = 0.0;
  for (var delay = -1600; delay <= 1600; delay++) {
    var ab = 0.0, aa = 0.0, bb = 0.0;
    for (var i = 32000; i < 48000; i++) {
      final x = a[i], y = b[i + delay];
      ab += x * y;
      aa += x * x;
      bb += y * y;
    }
    best = max(best, ab / sqrt(aa * bb));
  }
  return best;
}

void main() {
  group(
    'system decoder',
    () {
      for (final (file, original) in [
        ('$_samples/english.m4a', 'english.wav'),
        ('$_samples/hindi.mp3', 'hindi.wav'),
        // Stereo at 44.1 kHz, as most phones record.
        ('test/data/stereo.m4a', 'hindi.wav'),
      ]) {
        test('$file sounds like its original', () async {
          final decoded = await decodeAudioFile(file);
          final expected = await decodeAudioFile('$_originals/$original');
          expect(decoded.length, closeTo(expected.length, 3200));
          expect(similarity(expected, decoded), greaterThan(0.9));
        });
      }

      test('rejects a file that is not audio', () async {
        final folder = Directory.systemTemp.createTempSync('decoder');
        addTearDown(() => folder.deleteSync(recursive: true));
        final file = File('${folder.path}/हिंदी.mp3')
          ..writeAsStringSync('This is not audio. ' * 500);
        await expectLater(
          decodeAudioFile(file.path),
          throwsA(
            isA<AudioDecodeException>().having(
              (e) => e.reason,
              'reason',
              isIn([
                AudioDecodeFailure.unsupported,
                AudioDecodeFailure.noAudio,
              ]),
            ),
          ),
        );
      });
    },
    skip: Platform.environment['AUDIO_DECODER_LIBRARY'] == null
        ? 'AUDIO_DECODER_LIBRARY is not set'
        : null,
  );
}
