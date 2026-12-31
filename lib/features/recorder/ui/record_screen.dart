import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/format.dart';
import '../../../l10n/app_localizations.dart';
import '../../settings/ui/language_pickers.dart';
import '../logic/recorder_controller.dart';

/// Records from the microphone. Closes with the saved recording, or with null
/// if the user discards it.
class RecordScreen extends ConsumerWidget {
  const RecordScreen({super.key});

  Future<void> _start(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final time = DateFormat.yMMMd(locale).add_jm().format(DateTime.now());
    return ref
        .read(recorderControllerProvider.notifier)
        .start(
          title: l10n.recordingTitle(time),
          notification: l10n.recordingNow,
        );
  }

  Future<void> _stop(BuildContext context, WidgetRef ref) async {
    final recording = await ref
        .read(recorderControllerProvider.notifier)
        .stop();
    if (recording != null && context.mounted) context.pop(recording);
  }

  Future<void> _confirmDiscard(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.discardQuestion),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.keepRecording),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.discard),
          ),
        ],
      ),
    );
    if (discard != true) return;
    await ref.read(recorderControllerProvider.notifier).discard();
    if (context.mounted) context.pop();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(recorderControllerProvider);
    final controller = ref.read(recorderControllerProvider.notifier);
    final theme = Theme.of(context);

    return PopScope(
      canPop: state.phase == RecorderPhase.idle,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && state.active) _confirmDiscard(context, ref);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.record)),
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const SpeechLanguagePicker(),
                const SizedBox(height: 48),
                Text(
                  formatTimestamp(state.elapsed),
                  style: theme.textTheme.displayMedium,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: 240,
                  child: LinearProgressIndicator(
                    value: state.level,
                    semanticsLabel: l10n.soundLevel,
                  ),
                ),
                const SizedBox(height: 16),
                Text(switch (state.phase) {
                  RecorderPhase.recording => l10n.recordingNow,
                  RecorderPhase.paused => l10n.paused,
                  _ => '',
                }),
                const SizedBox(height: 32),
                if (state.active)
                  Wrap(
                    spacing: 16,
                    runSpacing: 8,
                    children: [
                      if (state.phase == RecorderPhase.recording)
                        OutlinedButton.icon(
                          onPressed: controller.pause,
                          icon: const Icon(Icons.pause),
                          label: Text(l10n.pause),
                        )
                      else
                        OutlinedButton.icon(
                          onPressed: controller.resume,
                          icon: const Icon(Icons.mic),
                          label: Text(l10n.resume),
                        ),
                      FilledButton.icon(
                        onPressed: () => _stop(context, ref),
                        icon: const Icon(Icons.stop),
                        label: Text(l10n.stopAndTranscribe),
                      ),
                    ],
                  )
                else
                  FilledButton.icon(
                    onPressed: state.phase == RecorderPhase.idle
                        ? () => _start(context, ref)
                        : null,
                    icon: const Icon(Icons.mic),
                    label: Text(l10n.startRecording),
                  ),
                if (state.failure case final failure?) ...[
                  const SizedBox(height: 24),
                  Text(
                    switch (failure) {
                      RecorderFailure.noPermission => l10n.microphoneDenied,
                      RecorderFailure.microphone => l10n.microphoneFailed,
                    },
                    textAlign: TextAlign.center,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
