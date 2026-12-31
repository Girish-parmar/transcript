import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:audio_decoder/audio_decoder.dart';

Uint8List wav({
  int channels = 1,
  int rate = 16000,
  int bits = 16,
  List<int> samples = const [0, 16384, -32768],
  int? declaredSize,
  bool extraChunk = false,
}) {
  final bytes = BytesBuilder();
  void int32(int v) => bytes.add(
    Uint8List(4)..buffer.asByteData().setUint32(0, v, Endian.little),
  );
  void int16(int v) => bytes.add(
    Uint8List(2)..buffer.asByteData().setInt16(0, v, Endian.little),
  );
  bytes.add('RIFF'.codeUnits);
  int32(0);
  bytes.add('WAVEfmt '.codeUnits);
  int32(16);
  int16(1);
  int16(channels);
  int32(rate);
  int32(rate * channels * bits ~/ 8);
  int16(channels * bits ~/ 8);
  int16(bits);
  if (extraChunk) {
    bytes.add('LIST'.codeUnits);
    int32(3);
    bytes.add([1, 2, 3, 0]); // Odd sizes are padded to an even length.
  }
  bytes.add('data'.codeUnits);
  int32(declaredSize ?? samples.length * 2);
  samples.forEach(int16);
  return bytes.toBytes();
}

void main() {
  test('reads samples and skips other chunks', () {
    expect(readWav(wav()), [0, 0.5, -1]);
    expect(readWav(wav(extraChunk: true)), [0, 0.5, -1]);
  });

  test('reads what is there when the size is wrong', () {
    expect(readWav(wav(declaredSize: 0xFFFFFFFF)), [0, 0.5, -1]);
    expect(readWav(wav(declaredSize: 0)), [0, 0.5, -1]);
  });

  for (final (name, bytes) in [
    ('stereo', wav(channels: 2)),
    ('44.1 kHz', wav(rate: 44100)),
    ('8-bit', wav(bits: 8)),
    ('empty', wav(samples: [])),
    ('truncated', Uint8List.sublistView(wav(), 0, 30)),
    ('not a WAV', Uint8List.fromList('ID3 this is an mp3'.codeUnits)),
    ('zero bytes', Uint8List(0)),
  ]) {
    test('rejects $name', () {
      expect(() => readWav(bytes), throwsA(isA<WavFormatException>()));
    });
  }

  group('repairing a recording that was cut short', () {
    late Directory directory;
    late File file;
    setUp(() {
      directory = Directory.systemTemp.createTempSync('wav');
      file = File('${directory.path}/a.wav');
    });
    tearDown(() => directory.deleteSync(recursive: true));

    test('writes the missing header and keeps the audio', () async {
      final complete = wav();
      file.writeAsBytesSync([...Uint8List(44), ...complete.skip(44)]);
      expect(await repairRecording(file), isTrue);
      expect(file.lengthSync(), complete.length);
      expect(readWav(file.readAsBytesSync()), [0, 0.5, -1]);
    });

    test('leaves a complete file alone', () async {
      file.writeAsBytesSync(wav());
      expect(await repairRecording(file), isTrue);
      expect(file.readAsBytesSync(), wav());
    });

    test('reports files without audio', () async {
      expect(await repairRecording(file), isFalse);
      file.writeAsBytesSync(Uint8List(44));
      expect(await repairRecording(file), isFalse);
    });
  });
}
