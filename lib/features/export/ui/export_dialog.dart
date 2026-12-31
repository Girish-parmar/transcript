import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/database/database.dart';
import '../../../l10n/app_localizations.dart';
import '../logic/file_exporter.dart';
import '../logic/transcript_file.dart';

/// Lets the user pick a file type, then save or share the transcript.
class ExportDialog extends ConsumerStatefulWidget {
  const ExportDialog({required this.title, required this.lines, super.key});

  final String title;
  final List<Segment> lines;

  @override
  ConsumerState<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends ConsumerState<ExportDialog> {
  ExportFormat _format = ExportFormat.docx;
  bool _busy = false;
  bool _failed = false;

  /// Runs [action], which returns whether the dialog is finished.
  Future<void> _run(
    Future<bool> Function(FileExporter exporter, TranscriptFile file) action,
  ) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    var finished = false;
    try {
      finished = await action(
        ref.read(fileExporterProvider),
        TranscriptFile(_format, widget.title, widget.lines),
      );
    } on Exception {
      _failed = true;
    }
    if (!mounted) return;
    if (finished) {
      Navigator.pop(context);
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _save() {
    final messenger = ScaffoldMessenger.of(context);
    final message = AppLocalizations.of(context).fileSaved;
    return _run((exporter, file) async {
      final saved = await exporter.save(file);
      if (saved) messenger.showSnackBar(SnackBar(content: Text(message)));
      return saved;
    });
  }

  Future<void> _share() => _run((exporter, file) async {
    await exporter.share(file);
    return true;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.export),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<ExportFormat>(
              groupValue: _format,
              onChanged: (format) => setState(() => _format = format!),
              child: Column(
                children: [
                  for (final (format, name, use) in [
                    (ExportFormat.docx, l10n.formatWord, l10n.formatWordUse),
                    (ExportFormat.txt, l10n.formatText, l10n.formatTextUse),
                    (ExportFormat.srt, l10n.formatSrt, l10n.formatSrtUse),
                  ])
                    RadioListTile(
                      value: format,
                      title: Text(name),
                      subtitle: Text(use),
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
            if (_failed)
              Text(
                l10n.exportFailed,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        if (ref.watch(fileExporterProvider).canShare)
          TextButton(onPressed: _busy ? null : _share, child: Text(l10n.share)),
        FilledButton(onPressed: _busy ? null : _save, child: Text(l10n.save)),
      ],
    );
  }
}
