import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:record/record.dart';

enum MicrophoneState { recording, paused, stopped }

/// The microphone. Replaced in tests.
abstract interface class VoiceRecorder {
  /// Asks the user for permission if needed.
  Future<bool> hasPermission();

  /// Records 16 kHz mono WAV to [path].
  Future<void> start(String path);
  Future<void> pause();
  Future<void> resume();
  Future<void> stop();
  Future<void> dispose();

  /// Also reports changes the user did not make, such as a phone call.
  Stream<MicrophoneState> get states;

  /// Loudness from 0 (silent) to 1.
  Stream<double> get levels;
}

final voiceRecorderProvider = Provider<VoiceRecorder Function()>(
  (ref) => _SystemRecorder.new,
);

class _SystemRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  @override
  Future<void> start(String path) => _recorder.start(
    const RecordConfig(
      encoder: AudioEncoder.wav,
      sampleRate: 16000,
      numChannels: 1,
    ),
    path: path,
  );

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Future<void> stop() => _recorder.stop();

  @override
  Future<void> dispose() => _recorder.dispose();

  @override
  Stream<MicrophoneState> get states => _recorder.onStateChanged().map(
    (state) => switch (state) {
      RecordState.record => MicrophoneState.recording,
      RecordState.pause => MicrophoneState.paused,
      RecordState.stop => MicrophoneState.stopped,
    },
  );

  // Speech is roughly between -50 and 0 decibels.
  @override
  Stream<double> get levels => _recorder
      .onAmplitudeChanged(const Duration(milliseconds: 100))
      .map((level) => ((level.current + 50) / 50).clamp(0, 1).toDouble());
}
