import 'dart:io';
import 'dart:typed_data';

import 'package:audio_decoder/audio_decoder.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:whisper_engine/whisper_engine.dart';

import '../../../data/database/database.dart';
import '../../../data/database/recording_repository.dart';
import '../../../data/models/model_controller.dart';
import '../../../data/models/speech_model.dart';
import '../../../platform/background_work.dart';
import '../../settings/logic/settings.dart';

enum TranscriptionOutcome {
  done,
  cancelled,
  unsupportedAudio,
  noAudio,
  outOfMemory,
  noMediaComponents,
  modelLoad,
  failed,
}

class TranscriptionState {
  const TranscriptionState({this.busy = false, this.progress = 0});

  final bool busy;
  final double progress;
}

/// Loads the engine for a model file. Replaced in tests.
final engineLoaderProvider =
    Provider<Future<TranscriptionEngine> Function(String modelPath)>(
      (ref) => WhisperEngine.load,
    );

/// Reads an audio file as 16 kHz mono samples. Replaced in tests.
final audioDecoderProvider =
    Provider<Future<Float32List> Function(String path)>(
      (ref) => decodeAudioFile,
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

  /// Transcribes a saved recording with the current settings and saves the
  /// result. If it does not finish, the audio and any earlier transcript stay.
  Future<TranscriptionOutcome> transcribe(
    Recording recording, {
    required String notification,
  }) async {
    if (state.busy) return TranscriptionOutcome.cancelled;
    _cancelled = false;
    state = const TranscriptionState(busy: true);
    final repository = ref.read(recordingRepositoryProvider);
    final background = ref.read(backgroundWorkProvider);
    final hadTranscript = recording.language != null;
    var outcome = TranscriptionOutcome.failed;
    try {
      await repository.setStatus(recording.id, RecordingStatus.running);
      await background.startTranscribing(notification);
      outcome = await _run(recording, repository);
    } finally {
      await background.stop();
      if (outcome != TranscriptionOutcome.done) {
        await repository.setStatus(recording.id, switch (outcome) {
          _ when hadTranscript => RecordingStatus.done,
          TranscriptionOutcome.cancelled => RecordingStatus.pending,
          _ => RecordingStatus.failed,
        });
      }
      state = const TranscriptionState();
    }
    return outcome;
  }

  Future<TranscriptionOutcome> _run(
    Recording recording,
    RecordingRepository repository,
  ) async {
    final settings = ref.read(settingsProvider);
    final Float32List samples;
    try {
      samples = await ref.read(audioDecoderProvider)(
        repository.audioFile(recording).path,
      );
    } on AudioDecodeException catch (error) {
      return switch (error.reason) {
        AudioDecodeFailure.unsupported => TranscriptionOutcome.unsupportedAudio,
        AudioDecodeFailure.noAudio => TranscriptionOutcome.noAudio,
        AudioDecodeFailure.outOfMemory => TranscriptionOutcome.outOfMemory,
        AudioDecodeFailure.noMediaComponents =>
          TranscriptionOutcome.noMediaComponents,
      };
    } on FileSystemException {
      return TranscriptionOutcome.unsupportedAudio;
    }
    await repository.setDuration(
      recording.id,
      Duration(milliseconds: samples.length ~/ 16),
    );
    if (_cancelled) return TranscriptionOutcome.cancelled;

    final TranscriptionEngine engine;
    try {
      engine = await _loadEngine(settings.model);
    } on TranscriptionException {
      return TranscriptionOutcome.modelLoad;
    }
    if (_cancelled) return TranscriptionOutcome.cancelled;

    final stopwatch = Stopwatch()..start();
    try {
      final result = await engine.transcribe(
        samples,
        language: settings.language,
        onProgress: (progress) =>
            state = TranscriptionState(busy: true, progress: progress),
      );
      await repository.saveTranscript(
        recording.id,
        result,
        model: settings.model.name,
        timeTaken: stopwatch.elapsed,
      );
      return TranscriptionOutcome.done;
    } on TranscriptionCancelled {
      return TranscriptionOutcome.cancelled;
    } on TranscriptionException {
      return TranscriptionOutcome.failed;
    }
  }

  void cancel() {
    _cancelled = true;
    _engine?.cancel();
  }
}
