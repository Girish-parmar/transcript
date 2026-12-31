import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import 'language_pickers.dart';
import 'model_list.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const InterfaceLanguagePicker(),
          const HindiScriptPicker(),
          const Divider(height: 32),
          const ModelList(),
          const Divider(height: 32),
          Text(
            l10n.sampleCredits,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
