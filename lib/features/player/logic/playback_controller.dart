import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/database/recording_repository.dart';
import 'audio_playback.dart';

class PlaybackState {
  const PlaybackState({
    this.playing = false,
    this.position = Duration.zero,
    this.duration,
    this.failed = false,
  });

  final bool playing;
  final Duration position;

  /// Null until the file is opened.
  final Duration? duration;
  final bool failed;

  PlaybackState copyWith({
    bool? playing,
    Duration? position,
    Duration? duration,
  }) => PlaybackState(
    playing: playing ?? this.playing,
    position: position ?? this.position,
    duration: duration ?? this.duration,
  );
}

/// Plays the audio of one recording. Closes the file when nothing on screen
/// shows it any more; invalidate the provider to stop all playback.
final playbackControllerProvider = NotifierProvider.autoDispose
    .family<PlaybackController, PlaybackState, int>(PlaybackController.new);

class PlaybackController extends Notifier<PlaybackState> {
  PlaybackController(this.recordingId);

  /// Without a report of progress for this long, playback has stopped.
  static const _stalled = Duration(seconds: 2);

  final int recordingId;
  AudioPlayback? _player;
  Future<void>? _loading;
  List<StreamSubscription<void>> _subscriptions = const [];
  Duration _still = Duration.zero;

  @override
  PlaybackState build() {
    ref.onDispose(release);
    return const PlaybackState();
  }

  /// Runs [action] on the opened player. Shows a failure instead of throwing:
  /// the player reports problems as several kinds of errors.
  Future<void> _use(Future<void> Function(AudioPlayback player) action) async {
    final player = _player ??= ref.read(audioPlaybackProvider)();
    try {
      await (_loading ??= _load(player));
      if (_player == player) await action(player);
    } catch (_) {
      await _fail(player);
    }
  }

  Future<void> _fail(AudioPlayback player) async {
    if (_player != player) return;
    await release();
    if (ref.mounted) state = const PlaybackState(failed: true);
  }

  Future<void> _load(AudioPlayback player) async {
    final repository = ref.read(recordingRepositoryProvider);
    final recording = await repository.find(recordingId);
    if (recording == null || _player != player) return;
    _subscriptions = [
      player.positions.listen(_onPosition),
      player.completed.listen(
        (_) => state = PlaybackState(duration: state.duration),
        // For example, the computer has no speakers.
        onError: (Object _) => _fail(player),
      ),
    ];
    final duration = await player.load(repository.audioFile(recording).path);
    if (_player == player) state = PlaybackState(duration: duration);
  }

  void _onPosition(Duration position) {
    // A phone call or another app can stop the sound without any message.
    _still = state.playing && position == state.position
        ? _still + positionInterval
        : Duration.zero;
    if (_still >= _stalled) {
      _still = Duration.zero;
      unawaited(pause());
    } else if (state.playing) {
      state = state.copyWith(position: position);
    }
  }

  Future<void> play() => _use((player) async {
    await player.play();
    if (_player == player) state = state.copyWith(playing: true);
  });

  Future<void> pause() => _use((player) async {
    await player.pause();
    if (_player == player) state = state.copyWith(playing: false);
  });

  Future<void> seek(Duration position) => _use((player) async {
    await player.seek(position);
    if (_player == player) state = state.copyWith(position: position);
  });

  Future<void> playFrom(Duration position) async {
    await seek(position);
    if (ref.mounted && !state.failed) await play();
  }

  /// Closes the file. Windows cannot delete it while it is open.
  Future<void> release() async {
    final player = _player;
    _player = null;
    _loading = null;
    _still = Duration.zero;
    final subscriptions = _subscriptions;
    _subscriptions = const [];
    for (final subscription in subscriptions) {
      await subscription.cancel();
    }
    await player?.dispose();
  }
}
