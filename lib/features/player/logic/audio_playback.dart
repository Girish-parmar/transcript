import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The device's audio player. Replaced in tests.
abstract interface class AudioPlayback {
  /// Opens a file and returns its length, if known.
  Future<Duration?> load(String path);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);

  /// Stops and lets go of the file.
  Future<void> dispose();

  /// Reported regularly while playing.
  Stream<Duration> get positions;

  /// The end of the audio was reached.
  Stream<void> get completed;
}

/// How often [AudioPlayback.positions] reports.
const positionInterval = Duration(milliseconds: 200);

final audioPlaybackProvider = Provider<AudioPlayback Function()>(
  (ref) => _SystemPlayback.new,
);

class _SystemPlayback implements AudioPlayback {
  _SystemPlayback() {
    _player.positionUpdater = TimerPositionUpdater(
      getPosition: _player.getCurrentPosition,
      interval: positionInterval,
    );
  }

  final _player = AudioPlayer();

  @override
  Future<Duration?> load(String path) async {
    // Keeps the file open at the end, so it can be played again.
    await _player.setReleaseMode(ReleaseMode.stop);
    await _player.setSource(DeviceFileSource(path));
    return _player.getDuration();
  }

  @override
  Future<void> play() => _player.resume();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> dispose() => _player.dispose();

  @override
  Stream<Duration> get positions => _player.onPositionChanged;

  @override
  Stream<void> get completed => _player.onPlayerComplete;
}
