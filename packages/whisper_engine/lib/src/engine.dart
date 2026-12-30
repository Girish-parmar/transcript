import 'dart:typed_data';

/// What the user asked for. [auto] only ever resolves to Hindi or English.
enum LanguageChoice { hindi, english, auto }

/// The language a transcript was made in.
enum SpokenLanguage { hindi, english }

class TranscriptSegment {
  const TranscriptSegment({
    required this.start,
    required this.end,
    required this.text,
  });

  final Duration start;
  final Duration end;
  final String text;
}

class TranscriptionResult {
  const TranscriptionResult({required this.language, required this.segments});

  final SpokenLanguage language;
  final List<TranscriptSegment> segments;
}

class TranscriptionException implements Exception {
  const TranscriptionException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TranscriptionCancelled implements Exception {
  const TranscriptionCancelled();
}

/// Turns speech into text. Screens depend on this rather than on Whisper, so
/// another engine can be added without changing them.
abstract interface class TranscriptionEngine {
  /// Transcribes 16 kHz mono [samples] in the range -1 to 1.
  ///
  /// [onProgress] receives values from 0 to 1. Throws [TranscriptionCancelled]
  /// after [cancel], and [TranscriptionException] on failure.
  Future<TranscriptionResult> transcribe(
    Float32List samples, {
    required LanguageChoice language,
    void Function(double progress)? onProgress,
  });

  /// Stops the running transcription, if there is one.
  void cancel();

  /// Releases the model. The engine cannot be used afterwards.
  Future<void> dispose();
}
