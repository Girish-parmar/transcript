import 'dart:io';
import 'dart:typed_data';

class WavFormatException implements Exception {
  const WavFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Reads a 16-bit, 16 kHz, mono WAV file into samples between -1 and 1.
///
/// Throws [WavFormatException] for any other kind of file.
Float32List readWav(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  String tag(int offset) =>
      String.fromCharCodes(bytes.sublist(offset, offset + 4));

  if (bytes.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const WavFormatException('This is not a WAV file.');
  }

  var formatFound = false;
  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final name = tag(offset);
    final size = data.getUint32(offset + 4, Endian.little);
    final start = offset + 8;

    if (name == 'fmt ') {
      if (size < 16 || start + 16 > bytes.length) break;
      final encoding = data.getUint16(start, Endian.little);
      final channels = data.getUint16(start + 2, Endian.little);
      final rate = data.getUint32(start + 4, Endian.little);
      final bits = data.getUint16(start + 14, Endian.little);
      // 0xFFFE is the "extensible" header some programs write for plain PCM;
      // the real encoding is then stored further on.
      final isPcm =
          encoding == 1 ||
          (encoding == 0xFFFE &&
              size >= 40 &&
              start + 26 <= bytes.length &&
              data.getUint16(start + 24, Endian.little) == 1);
      if (!isPcm || channels != 1 || rate != 16000 || bits != 16) {
        throw WavFormatException(
          'Only 16-bit, 16 kHz, mono WAV files are supported for now '
          '(this one is $bits-bit, $rate Hz, $channels channel(s)).',
        );
      }
      formatFound = true;
    } else if (name == 'data') {
      if (!formatFound) break;
      // Recorders that were interrupted leave zero or a wrong size here, so use
      // the file's own length then.
      final available = bytes.length - start;
      final count = (size == 0 || size > available ? available : size) ~/ 2;
      if (count == 0) {
        throw const WavFormatException('This WAV file contains no audio.');
      }
      final samples = Float32List(count);
      for (var i = 0; i < count; i++) {
        samples[i] = data.getInt16(start + i * 2, Endian.little) / 32768;
      }
      return samples;
    }
    offset = start + size + (size & 1);
  }
  throw const WavFormatException('This WAV file is damaged.');
}

/// Adds the missing header to a recording that was cut short.
///
/// On Android the recorder writes the 44-byte header only when it stops, so
/// after a crash the file starts with zeros. Returns false if the file is
/// missing or holds no audio.
Future<bool> repairRecording(File file) async {
  const headerSize = 44;
  if (!await file.exists() || await file.length() <= headerSize) return false;
  final opened = await file.open(mode: FileMode.append);
  try {
    await opened.setPosition(0);
    final start = await opened.read(4);
    if (start.any((byte) => byte != 0)) return true;
    final dataSize = await opened.length() - headerSize;
    final header = ByteData(headerSize);
    void tag(int offset, String text) {
      for (final (i, unit) in text.codeUnits.indexed) {
        header.setUint8(offset + i, unit);
      }
    }

    tag(0, 'RIFF');
    header.setUint32(4, dataSize + headerSize - 8, Endian.little);
    tag(8, 'WAVEfmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); // PCM
    header.setUint16(22, 1, Endian.little); // Channels
    header.setUint32(24, 16000, Endian.little);
    header.setUint32(28, 32000, Endian.little); // Bytes per second
    header.setUint16(32, 2, Endian.little); // Bytes per sample
    header.setUint16(34, 16, Endian.little); // Bits per sample
    tag(36, 'data');
    header.setUint32(40, dataSize, Endian.little);
    await opened.setPosition(0);
    await opened.writeFrom(header.buffer.asUint8List());
    return true;
  } finally {
    await opened.close();
  }
}
