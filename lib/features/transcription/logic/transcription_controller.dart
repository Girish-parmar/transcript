import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whisper_engine/whisper_engine.dart';

import '../../../data/models/model_controller.dart';
import '../../../data/models/speech_model.dart';
import '../../settings/logic/settings.dart';

class Transcript {
  const Transcript({
    required this.title,
    required this.result,
    required this.audioLength,
    required this.timeTaken,
  });

  final String title;
  final TranscriptionResult result;
  final Duration audioLength;
  final Duration timeTaken;

  String get text => result.segments.map((segment) => segment.text).join('\n');
}

enum TranscriptionFailure { unsupportedAudio, modelLoad, transcription }

class TranscriptionState {
  const TranscriptionState({
    this.transcripts = const [],
    this.busy = false,
    this.progress = 0,
  });

  /// Newest first. Kept in memory only, until the database is added.
  final List<Transcript> transcripts;
  final bool busy;
  final double progress;
}

/// Loads the engine for a model file. Replaced in tests.
final engineLoaderProvider =
    Provider<Future<TranscriptionEngine> Function(String modelPath)>(
      (ref) => WhisperEngine.load,
    );

final transcriptionControllerProvider =
    NotifierProvider<TranscriptionController, TranscriptionState>(
      TranscriptionController.new,
    );

class TranscriptionController extends Notifier<TranscriptionState> {
  TranscriptionEngine? _engine;
  SpeechModel? _engineModel;
  bool _cancelled = false;

  @override
  TranscriptionState build() {
    ref.onDispose(() => _engine?.dispose());
    return const TranscriptionState();
  }

  Future<TranscriptionEngine> _loadEngine(SpeechModel model) async {
    final current = _engine;
    if (current != null && _engineModel == model) return current;
    // Free the old model first: two in memory could exhaust a phone.
    _engine = null;
    await current?.dispose();
    final path = ref.read(modelStoreProvider).fileFor(model).path;
    final engine = await ref.read(engineLoaderProvider)(path);
    _engine = engine;
    _engineModel = model;
    return engine;
  }

  /// Transcribes a WAV file with the current settings and adds the result to
  /// the list. Returns the reason if it fails, or null if it finishes or is
  /// cancelled.
  Future<TranscriptionFailure?> transcribe(String title, Uint8List wav) async {
    if (state.busy) return null;
    _cancelled = false;
    final transcripts = state.transcripts;
    final settings = ref.read(settingsProvider);

    final Float32List samples;
    try {
      samples = readWav(wav);
    } on WavFormatException {
      return TranscriptionFailure.unsupportedAudio;
    }

    state = TranscriptionState(transcripts: transcripts, busy: true);
    var finished = transcripts;
    try {
      final TranscriptionEngine engine;
      try {
        engine = await _loadEngine(settings.model);
      } on TranscriptionException {
        return TranscriptionFailure.modelLoad;
      }
      if (_cancelled) return null;

      final stopwatch = Stopwatch()..start();
      final result = await engine.transcribe(
        samples,
        language: settings.language,
        onProgress: (progress) => state = TranscriptionState(
          transcripts: transcripts,
          busy: true,
          progress: progress,
        ),
      );
      finished = [
        Transcript(
          title: title,
          result: result,
          audioLength: Duration(milliseconds: samples.length ~/ 16),
          timeTaken: stopwatch.elapsed,
        ),
        ...transcripts,
      ];
      return null;
    } on TranscriptionCancelled {
      return null;
    } on TranscriptionException {
      return TranscriptionFailure.transcription;
    } finally {
      state = TranscriptionState(transcripts: finished);
    }
  }

  void cancel() {
    _cancelled = true;
    _engine?.cancel();
  }
}
