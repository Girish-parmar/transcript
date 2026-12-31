import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../data/database/database.dart';
import '../../../data/models/model_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../../player/logic/playback_controller.dart';
import '../../settings/logic/settings.dart';
import '../logic/transcription_controller.dart';
import 'progress_screen.dart';

/// Transcribes [recording] behind the progress screen, then closes that screen
/// and explains any problem. Opens settings instead if the model is missing.
Future<TranscriptionOutcome> runTranscription(
  BuildContext context,
  WidgetRef ref,
  Recording recording,
) async {
  final l10n = AppLocalizations.of(context);
  final router = GoRouter.of(context);
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final controller = ref.read(transcriptionControllerProvider.notifier);

  // The model can be deleted in settings after setup.
  final model = ref.read(settingsProvider).model;
  if (!ref.read(modelControllerProvider).ready.contains(model)) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.modelMissing)));
    router.push(Routes.settings);
    return TranscriptionOutcome.cancelled;
  }

  ref.invalidate(playbackControllerProvider);

  // Not a named route: those open a moment later, so closing one again when the
  // audio fails at once could close the wrong screen.
  final progress = MaterialPageRoute<void>(
    builder: (_) => const ProgressScreen(),
  );
  navigator.push(progress);
  var outcome = TranscriptionOutcome.failed;
  try {
    outcome = await controller.transcribe(
      recording,
      notification: l10n.transcribing,
    );
  } finally {
    if (progress.isCurrent) {
      navigator.pop();
    } else if (progress.isActive) {
      navigator.removeRoute(progress);
    }
  }
  final message = switch (outcome) {
    TranscriptionOutcome.done || TranscriptionOutcome.cancelled => null,
    TranscriptionOutcome.unsupportedAudio => l10n.unsupportedAudio,
    TranscriptionOutcome.noAudio => l10n.noSpeech,
    TranscriptionOutcome.outOfMemory => l10n.audioTooLong,
    TranscriptionOutcome.noMediaComponents => l10n.noMediaComponents,
    TranscriptionOutcome.modelLoad => l10n.modelLoadFailed,
    TranscriptionOutcome.failed => l10n.transcriptionFailed,
  };
  if (message != null) {
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
  return outcome;
}
