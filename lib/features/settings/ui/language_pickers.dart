import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:whisper_engine/whisper_engine.dart';

import '../../../l10n/app_localizations.dart';
import '../logic/settings.dart';

/// Chooses the language of the app's own text.
class InterfaceLanguagePicker extends ConsumerWidget {
  const InterfaceLanguagePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.interfaceLanguage),
      trailing: DropdownButton<String>(
        value:
            ref.watch(settingsProvider.select((s) => s.locale))?.languageCode ??
            '',
        items: [
          DropdownMenuItem(value: '', child: Text(l10n.systemDefault)),
          // Each language is shown in its own script so anyone can find theirs.
          const DropdownMenuItem(value: 'en', child: Text('English')),
          const DropdownMenuItem(value: 'hi', child: Text('हिन्दी')),
        ],
        onChanged: (code) => ref
            .read(settingsProvider.notifier)
            .setLocale(code == null || code.isEmpty ? null : Locale(code)),
      ),
    );
  }
}

/// Chooses the language being spoken in the audio.
class SpeechLanguagePicker extends ConsumerWidget {
  const SpeechLanguagePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.speechLanguage),
        const SizedBox(height: 8),
        SegmentedButton<LanguageChoice>(
          segments: [
            ButtonSegment(value: LanguageChoice.auto, label: Text(l10n.auto)),
            ButtonSegment(value: LanguageChoice.hindi, label: Text(l10n.hindi)),
            ButtonSegment(
              value: LanguageChoice.english,
              label: Text(l10n.english),
            ),
          ],
          selected: {ref.watch(settingsProvider.select((s) => s.language))},
          onSelectionChanged: (choice) =>
              ref.read(settingsProvider.notifier).setLanguage(choice.single),
        ),
      ],
    );
  }
}
