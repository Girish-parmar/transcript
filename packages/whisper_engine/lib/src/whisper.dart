import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import 'engine.dart';

final class _Engine extends Opaque {}

/// Functions declared in src/engine.h. Each isolate opens its own copy; they
/// all refer to the same loaded library.
class _Bindings {
  _Bindings(DynamicLibrary library)
    : load = library
          .lookupFunction<
            Pointer<_Engine> Function(Pointer<Utf8>),
            Pointer<_Engine> Function(Pointer<Utf8>)
          >('we_load'),
      free = library
          .lookupFunction<
            Void Function(Pointer<_Engine>),
            void Function(Pointer<_Engine>)
          >('we_free'),
      transcribe = library
          .lookupFunction<
            Int32 Function(
              Pointer<_Engine>,
              Pointer<Float>,
              Int32,
              Pointer<Utf8>,
              Int32,
            ),
            int Function(
              Pointer<_Engine>,
              Pointer<Float>,
              int,
              Pointer<Utf8>,
              int,
            )
          >('we_transcribe'),
      progress = library
          .lookupFunction<
            Int32 Function(Pointer<_Engine>),
            int Function(Pointer<_Engine>)
          >('we_progress'),
      cancel = library
          .lookupFunction<
            Void Function(Pointer<_Engine>),
            void Function(Pointer<_Engine>)
          >('we_cancel'),
      language = library
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<_Engine>),
            Pointer<Utf8> Function(Pointer<_Engine>)
          >('we_language'),
      segmentCount = library
          .lookupFunction<
            Int32 Function(Pointer<_Engine>),
            int Function(Pointer<_Engine>)
          >('we_segment_count'),
      segmentStart = library
          .lookupFunction<
            Int64 Function(Pointer<_Engine>, Int32),
            int Function(Pointer<_Engine>, int)
          >('we_segment_start_ms'),
      segmentEnd = library
          .lookupFunction<
            Int64 Function(Pointer<_Engine>, Int32),
            int Function(Pointer<_Engine>, int)
          >('we_segment_end_ms'),
      segmentText = library
          .lookupFunction<
            Pointer<Utf8> Function(Pointer<_Engine>, Int32),
            Pointer<Utf8> Function(Pointer<_Engine>, int)
          >('we_segment_text');

  static final _Bindings instance = _Bindings(
    DynamicLibrary.open(
      // Lets tests point at a library that is not bundled with an app.
      Platform.environment['WHISPER_ENGINE_LIBRARY'] ??
          (Platform.isWindows ? 'whisper_engine.dll' : 'libwhisper_engine.so'),
    ),
  );

  final Pointer<_Engine> Function(Pointer<Utf8>) load;
  final void Function(Pointer<_Engine>) free;
  final int Function(Pointer<_Engine>, Pointer<Float>, int, Pointer<Utf8>, int)
  transcribe;
  final int Function(Pointer<_Engine>) progress;
  final void Function(Pointer<_Engine>) cancel;
  final Pointer<Utf8> Function(Pointer<_Engine>) language;
  final int Function(Pointer<_Engine>) segmentCount;
  final int Function(Pointer<_Engine>, int) segmentStart;
  final int Function(Pointer<_Engine>, int) segmentEnd;
  final Pointer<Utf8> Function(Pointer<_Engine>, int) segmentText;
}

/// [TranscriptionEngine] that runs whisper.cpp on this device.
class WhisperEngine implements TranscriptionEngine {
  WhisperEngine._(this._engine);

  /// Loads the model at [modelPath]. Throws [TranscriptionException] if it is
  /// missing, damaged or English-only.
  static Future<WhisperEngine> load(String modelPath) async {
    final address = await Isolate.run(() {
      final path = modelPath.toNativeUtf8();
      try {
        return _Bindings.instance.load(path).address;
      } finally {
        malloc.free(path);
      }
    });
    if (address == 0) {
      throw const TranscriptionException(
        'The speech model could not be loaded.',
      );
    }
    return WhisperEngine._(Pointer.fromAddress(address));
  }

  final Pointer<_Engine> _engine;
  Future<void>? _running;
  bool _disposed = false;

  @override
  Future<TranscriptionResult> transcribe(
    Float32List samples, {
    required LanguageChoice language,
    void Function(double progress)? onProgress,
  }) async {
    if (_disposed || _running != null) {
      throw StateError('The engine is disposed or already transcribing.');
    }
    final finished = Completer<void>();
    _running = finished.future;
    final buffer = malloc<Float>(samples.length);
    buffer.asTypedList(samples.length).setAll(0, samples);
    final poll = Timer.periodic(const Duration(milliseconds: 200), (_) {
      onProgress?.call(_Bindings.instance.progress(_engine) / 100);
    });
    try {
      return await _runInBackground(
        _engine.address,
        buffer.address,
        samples.length,
        language,
      );
    } finally {
      poll.cancel();
      malloc.free(buffer);
      _running = null;
      finished.complete();
    }
  }

  // Static so the closure sent to the other isolate captures only these values.
  static Future<TranscriptionResult> _runInBackground(
    int engineAddress,
    int samplesAddress,
    int sampleCount,
    LanguageChoice language,
  ) => Isolate.run(() {
    final bindings = _Bindings.instance;
    final engine = Pointer<_Engine>.fromAddress(engineAddress);
    final code = switch (language) {
      LanguageChoice.hindi => 'hi',
      LanguageChoice.english => 'en',
      LanguageChoice.auto => 'auto',
    }.toNativeUtf8();
    final int status;
    try {
      status = bindings.transcribe(
        engine,
        Pointer.fromAddress(samplesAddress),
        sampleCount,
        code,
        0,
      );
    } finally {
      malloc.free(code);
    }
    if (status == 1) throw const TranscriptionCancelled();
    if (status != 0) {
      throw const TranscriptionException('The audio could not be transcribed.');
    }
    return TranscriptionResult(
      language: bindings.language(engine).toDartString() == 'hi'
          ? SpokenLanguage.hindi
          : SpokenLanguage.english,
      segments: [
        for (var i = 0; i < bindings.segmentCount(engine); i++)
          TranscriptSegment(
            start: Duration(milliseconds: bindings.segmentStart(engine, i)),
            end: Duration(milliseconds: bindings.segmentEnd(engine, i)),
            text: _text(bindings.segmentText(engine, i)),
          ),
      ],
    );
  });

  // Whisper can split one Hindi character across two segments, which leaves
  // incomplete UTF-8 at the edges. Drop those bytes instead of failing.
  static String _text(Pointer<Utf8> text) {
    final bytes = text.cast<Uint8>().asTypedList(text.length);
    return const Utf8Decoder(allowMalformed: true)
        .convert(bytes)
        .replaceAll('\uFFFD', '')
        .trim();
  }

  @override
  void cancel() {
    if (_running != null) _Bindings.instance.cancel(_engine);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    cancel();
    await _running;
    _Bindings.instance.free(_engine);
  }
}
