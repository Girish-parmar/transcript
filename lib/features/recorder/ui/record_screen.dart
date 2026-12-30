import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';

/// Placeholder: microphone recording is the next build step.
class RecordScreen extends StatelessWidget {
  const RecordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.record)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(l10n.recordPending, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
