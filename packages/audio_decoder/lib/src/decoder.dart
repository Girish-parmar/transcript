import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'wav.dart';

enum AudioDecodeFailure {
  unsupported,
  noAudio,
  outOfMemory,

  /// This copy of Windows comes without media support ("N" editions).
  noMediaComponents,
}

class AudioDecodeException implements Exception {
  const AudioDecodeException(this.reason);

  final AudioDecodeFailure reason;

  @override
  String toString() => 'Audio could not be decoded: ${reason.name}';
}

typedef _DecodeNative = Int32 Function(
  Pointer<Utf8>,
  Pointer<Pointer<Float>>,
  Pointer<Int64>,
);
typedef _Decode = int Function(
  Pointer<Utf8>,
  Pointer<Pointer<Float>>,
  Pointer<Int64>,
);

DynamicLibrary _open() => DynamicLibrary.open(
  Platform.environment['AUDIO_DECODER_LIBRARY'] ??
      (Platform.isWindows ? 'audio_decoder.dll' : 'libaudio_decoder.so'),
);

/// Reads a WAV, MP3 or M4A file as 16 kHz mono samples between -1 and 1.
///
/// Runs in the background. Throws [AudioDecodeException] if it cannot.
Future<Float32List> decodeAudioFile(String path) async {
  // The app's own recordings are already in this format. Reading them directly
  // also works when a recording was interrupted.
  final plain = await Isolate.run(() => _readPlainWav(path));
  if (plain != null) return plain.materialize().asFloat32List();

  final (status, address, count) = await Isolate.run(() {
    final decode = _open().lookupFunction<_DecodeNative, _Decode>('ad_decode');
    return using((arena) {
      final samples = arena<Pointer<Float>>();
      final count = arena<Int64>();
      final status = decode(
        path.toNativeUtf8(allocator: arena),
        samples,
        count,
      );
      return (status, status == 0 ? samples.value.address : 0, count.value);
    });
  });
  if (status != 0) {
    throw AudioDecodeException(switch (status) {
      -2 => AudioDecodeFailure.noAudio,
      -3 => AudioDecodeFailure.outOfMemory,
      -4 => AudioDecodeFailure.noMediaComponents,
      _ => AudioDecodeFailure.unsupported,
    });
  }
  return Pointer<Float>.fromAddress(address).asTypedList(
    count,
    finalizer: _open().lookup<NativeFinalizerFunction>('ad_free'),
  );
}

TransferableTypedData? _readPlainWav(String path) {
  final file = File(path);
  final opened = file.openSync();
  try {
    if (String.fromCharCodes(opened.readSync(4)) != 'RIFF') return null;
  } finally {
    opened.closeSync();
  }
  try {
    return TransferableTypedData.fromList([readWav(file.readAsBytesSync())]);
  } on WavFormatException {
    return null;
  }
}
