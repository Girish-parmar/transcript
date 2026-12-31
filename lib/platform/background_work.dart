import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps the app working while the screen is off or another app is open.
///
/// Android stops background apps from using the microphone or processor unless
/// they show a notification. Windows needs nothing.
abstract interface class BackgroundWork {
  /// [notification] is the text shown to the user while the work runs.
  Future<void> startRecording(String notification);
  Future<void> startTranscribing(String notification);
  Future<void> stop();
}

final backgroundWorkProvider = Provider<BackgroundWork>(
  (ref) => Platform.isAndroid ? const _AndroidWork() : const _NoWork(),
);

class _AndroidWork implements BackgroundWork {
  const _AndroidWork();

  static const _channel = MethodChannel('transcript/background_work');

  Future<void> _start(String kind, String notification) async {
    try {
      await _channel.invokeMethod<void>('start', {
        'kind': kind,
        'text': notification,
      });
    } on PlatformException {
      // Android refused. The work still runs while the app is on screen.
    }
  }

  @override
  Future<void> startRecording(String notification) =>
      _start('recording', notification);

  @override
  Future<void> startTranscribing(String notification) =>
      _start('transcribing', notification);

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}

class _NoWork implements BackgroundWork {
  const _NoWork();

  @override
  Future<void> startRecording(String notification) async {}

  @override
  Future<void> startTranscribing(String notification) async {}

  @override
  Future<void> stop() async {}
}
