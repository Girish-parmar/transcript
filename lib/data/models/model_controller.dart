import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'model_store.dart';
import 'speech_model.dart';

/// Set at startup, once the app's storage folder is known.
final modelStoreProvider = Provider<ModelStore>(
  (ref) => throw UnimplementedError('modelStoreProvider must be overridden'),
);

class ModelsState {
  const ModelsState({
    this.ready = const {},
    this.downloading,
    this.progress = 0,
    this.failed = false,
  });

  final Set<SpeechModel> ready;
  final SpeechModel? downloading;
  final double progress;
  final bool failed;
}

final modelControllerProvider = NotifierProvider<ModelController, ModelsState>(
  ModelController.new,
);

class ModelController extends Notifier<ModelsState> {
  Completer<void>? _cancel;

  ModelStore get _store => ref.read(modelStoreProvider);

  Set<SpeechModel> _findReady() =>
      SpeechModel.values.where(_store.isReady).toSet();

  @override
  ModelsState build() => ModelsState(ready: _findReady());

  Future<void> download(SpeechModel model) async {
    if (state.downloading != null) return;
    final cancel = _cancel = Completer<void>();
    state = ModelsState(ready: state.ready, downloading: model);
    var shown = 0.0;
    var failed = false;
    try {
      await _store.download(
        model,
        cancelled: cancel.future,
        onProgress: (progress) {
          // Chunks arrive far more often than the screen needs to change.
          if (progress - shown < 0.01) return;
          shown = progress;
          state = ModelsState(
            ready: state.ready,
            downloading: model,
            progress: progress,
          );
        },
      );
    } on ModelDownloadException {
      failed = !cancel.isCompleted;
    }
    state = ModelsState(ready: _findReady(), failed: failed);
  }

  void cancelDownload() {
    final cancel = _cancel;
    if (cancel != null && !cancel.isCompleted) cancel.complete();
  }

  Future<void> delete(SpeechModel model) async {
    await _store.delete(model);
    state = ModelsState(
      ready: _findReady(),
      downloading: state.downloading,
      progress: state.progress,
    );
  }
}
