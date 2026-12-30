import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../logic/transcription_controller.dart';

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final progress = ref.watch(
      transcriptionControllerProvider.select((s) => s.progress),
    );
    // Leaving happens when the work stops; "back" cancels it first.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          ref.read(transcriptionControllerProvider.notifier).cancel();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.transcribing),
          automaticallyImplyLeading: false,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Whisper reports nothing during the first 30 seconds of audio.
                LinearProgressIndicator(value: progress == 0 ? null : progress),
                const SizedBox(height: 16),
                Text('${(progress * 100).round()}%'),
                const SizedBox(height: 8),
                Text(l10n.transcribingHint, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                OutlinedButton(
                  onPressed: ref
                      .read(transcriptionControllerProvider.notifier)
                      .cancel,
                  child: Text(l10n.cancel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
