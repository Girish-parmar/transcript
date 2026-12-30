import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/model_controller.dart';
import '../../../data/models/speech_model.dart';
import '../../../l10n/app_localizations.dart';
import '../../transcription/logic/transcription_controller.dart';
import '../logic/settings.dart';

/// Choose, download and delete speech models. Used in setup and settings.
class ModelList extends ConsumerWidget {
  const ModelList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final models = ref.watch(modelControllerProvider);
    final controller = ref.read(modelControllerProvider.notifier);
    final busy = ref.watch(
      transcriptionControllerProvider.select((s) => s.busy),
    );

    return RadioGroup<SpeechModel>(
      groupValue: ref.watch(settingsProvider.select((s) => s.model)),
      onChanged: (model) {
        if (model != null) ref.read(settingsProvider.notifier).setModel(model);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.chooseModel,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(l10n.modelHelp),
          for (final model in SpeechModel.values) ...[
            RadioListTile(
              value: model,
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${_name(l10n, model)} · ${l10n.modelSize(model.megabytes)}',
              ),
              subtitle: Text(_hint(l10n, model)),
              secondary: models.downloading == model
                  ? IconButton(
                      tooltip: l10n.cancel,
                      icon: const Icon(Icons.close),
                      onPressed: controller.cancelDownload,
                    )
                  : models.ready.contains(model)
                  ? IconButton(
                      tooltip: l10n.delete,
                      icon: const Icon(Icons.delete_outline),
                      onPressed: busy ? null : () => controller.delete(model),
                    )
                  : IconButton(
                      tooltip: l10n.download,
                      icon: const Icon(Icons.download),
                      onPressed: models.downloading != null
                          ? null
                          : () {
                              ref
                                  .read(settingsProvider.notifier)
                                  .setModel(model);
                              controller.download(model);
                            },
                    ),
            ),
            if (models.downloading == model)
              LinearProgressIndicator(value: models.progress),
          ],
          if (models.failed)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                l10n.downloadFailed,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
    );
  }

  String _name(AppLocalizations l10n, SpeechModel model) => switch (model) {
    SpeechModel.fast => l10n.modelFast,
    SpeechModel.balanced => l10n.modelBalanced,
    SpeechModel.accurate => l10n.modelAccurate,
  };

  String _hint(AppLocalizations l10n, SpeechModel model) => switch (model) {
    SpeechModel.fast => l10n.modelFastHint,
    SpeechModel.balanced => l10n.modelBalancedHint,
    SpeechModel.accurate => l10n.modelAccurateHint,
  };
}
