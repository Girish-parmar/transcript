import 'dart:async';

import 'package:audio_decoder/audio_decoder.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database/database.dart';
import '../../../data/database/recording_repository.dart';
import '../../../platform/background_work.dart';
import 'voice_recorder.dart';

enum RecorderPhase { idle, starting, recording, paused, saving }

enum RecorderFailure { noPermission, microphone }

class RecorderState {
  const RecorderState({
    this.phase = RecorderPhase.idle,
    this.elapsed = Duration.zero,
    this.level = 0,
    this.failure,
  });

  final RecorderPhase phase;
  final Duration elapsed;
  final double level;
  final RecorderFailure? failure;

  bool get active =>
      phase == RecorderPhase.recording || phase == RecorderPhase.paused;
}

final recorderControllerProvider =
    NotifierProvider<RecorderController, RecorderState>(RecorderController.new);

class RecorderController extends Notifier<RecorderState> {
  final _stopwatch = Stopwatch();
  VoiceRecorder? _recorder;
  Recording? _recording;
  List<StreamSubscription<void>> _subscriptions = const [];

  RecordingRepository get _repository => ref.read(recordingRepositoryProvider);

  @override
  RecorderState build() {
    ref.onDispose(() {
      for (final subscription in _subscriptions) {
        unawaited(subscription.cancel());
      }
      unawaited(_recorder?.dispose());
    });
    return const RecorderState();
  }

  void _show(RecorderPhase phase, {double level = 0}) => state = RecorderState(
    phase: phase,
    elapsed: _stopwatch.elapsed,
    level: level,
  );

  Future<void> start({
    required String title,
    required String notification,
  }) async {
    if (state.phase != RecorderPhase.idle) return;
    _stopwatch
      ..stop()
      ..reset();
    _show(RecorderPhase.starting);
    final recorder = _recorder = ref.read(voiceRecorderProvider)();
    final background = ref.read(backgroundWorkProvider);
    try {
      if (!await recorder.hasPermission()) {
        await _release();
        state = const RecorderState(failure: RecorderFailure.noPermission);
        return;
      }
      final recording = _recording = await _repository.create(
        title: title,
        extension: '.wav',
        source: RecordingSource.microphone,
      );
      await background.startRecording(notification);
      await recorder.start(_repository.audioFile(recording).path);
    } on Exception {
      await background.stop();
      await _release();
      final recording = _recording;
      _recording = null;
      if (recording != null) await _repository.delete(recording);
      state = const RecorderState(failure: RecorderFailure.microphone);
      return;
    }
    _stopwatch.start();
    _show(RecorderPhase.recording);
    _subscriptions = [
      recorder.states.listen(_onMicrophoneState),
      recorder.levels.listen((level) {
        if (state.phase == RecorderPhase.recording) {
          _show(RecorderPhase.recording, level: level);
        }
      }),
    ];
  }

  void _onMicrophoneState(MicrophoneState microphone) {
    if (!state.active) return;
    switch (microphone) {
      case MicrophoneState.recording:
        _stopwatch.start();
        _show(RecorderPhase.recording);
      // A microphone that stopped by itself is shown as paused, so the user
      // still decides whether to save. What was recorded is on disk.
      case MicrophoneState.paused || MicrophoneState.stopped:
        _stopwatch.stop();
        _show(RecorderPhase.paused);
    }
  }

  Future<void> pause() async {
    if (state.phase == RecorderPhase.recording) await _recorder?.pause();
  }

  Future<void> resume() async {
    if (state.phase == RecorderPhase.paused) await _recorder?.resume();
  }

  /// Saves the recording. Returns null if nothing was recorded.
  Future<Recording?> stop() async {
    if (!state.active) return null;
    final recording = await _finish();
    if (recording == null) return null;
    if (!await repairRecording(_repository.audioFile(recording))) {
      await _repository.delete(recording);
      state = const RecorderState(failure: RecorderFailure.microphone);
      return null;
    }
    await _repository.setStatus(recording.id, RecordingStatus.pending);
    state = const RecorderState();
    return recording;
  }

  Future<void> discard() async {
    if (!state.active) return;
    final recording = await _finish();
    if (recording != null) await _repository.delete(recording);
    state = const RecorderState();
  }

  Future<Recording?> _finish() async {
    _stopwatch.stop();
    _show(RecorderPhase.saving);
    try {
      await _recorder?.stop();
    } on Exception {
      // It may have stopped by itself; the file is checked afterwards.
    }
    await _release();
    await ref.read(backgroundWorkProvider).stop();
    final recording = _recording;
    _recording = null;
    return recording;
  }

  Future<void> _release() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions = const [];
    final recorder = _recorder;
    _recorder = null;
    await recorder?.dispose();
  }
}
