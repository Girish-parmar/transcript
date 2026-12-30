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
      // Recorders that were interrupted leave a wrong size here, so never read
      // past the end of the file.
      final available = bytes.length - start;
      final count = (size < available ? size : available) ~/ 2;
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
