import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../data/models/model_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../../settings/logic/settings.dart';
import '../../settings/ui/language_pickers.dart';
import '../../settings/ui/model_list.dart';

class SetupScreen extends ConsumerWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final model = ref.watch(settingsProvider.select((s) => s.model));
    final ready = ref.watch(modelControllerProvider).ready.contains(model);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.setupTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(l10n.setupIntro),
              const SizedBox(height: 16),
              const InterfaceLanguagePicker(),
              const SizedBox(height: 16),
              const ModelList(),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: ready
                    ? () async {
                        await ref.read(settingsProvider.notifier).finishSetup();
                        if (context.mounted) context.go(Routes.home);
                      }
                    : null,
                child: Text(l10n.continueAction),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
