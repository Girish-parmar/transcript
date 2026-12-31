import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:whisper_engine/whisper_engine.dart';

import '../../../app/format.dart';
import '../../../data/database/database.dart';
import '../../../data/database/recording_repository.dart';
import '../../../l10n/app_localizations.dart';
import '../../transcription/ui/run_transcription.dart';

/// One recording on its own page, for narrow windows.
class TranscriptScreen extends ConsumerWidget {
  const TranscriptScreen({required this.id, super.key});

  final int id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recording = ref.watch(recordingProvider(id)).value;
    return Scaffold(
      appBar: AppBar(title: Text(recording?.title ?? '')),
      body: recording == null
          ? null
          : TranscriptView(
              recording: recording,
              onDeleted: () => context.pop(),
            ),
    );
  }
}

enum _Action { transcribeAgain, rename, delete }

/// The text of a recording. Also shown beside the list in wide windows.
class TranscriptView extends ConsumerWidget {
  const TranscriptView({required this.recording, this.onDeleted, super.key});

  final Recording recording;
  final VoidCallback? onDeleted;

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final title = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(title: recording.title),
    );
    if (title == null || title.trim().isEmpty) return;
    await ref
        .read(recordingRepositoryProvider)
        .rename(recording.id, title.trim());
  }

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final repository = ref.read(recordingRepositoryProvider);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deleteQuestion(recording.title)),
        content: Text(l10n.deleteExplanation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (context.mounted) onDeleted?.call();
    await repository.delete(recording);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final segments = ref.watch(segmentsProvider(recording.id)).value ?? [];
    final done = recording.status == RecordingStatus.done;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(switch (recording.language) {
            SpokenLanguage.hindi => l10n.hindi,
            SpokenLanguage.english => l10n.english,
            null => recordingStatusText(l10n, recording),
          }),
          subtitle: _timing(l10n),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: l10n.copy,
                icon: const Icon(Icons.copy),
                onPressed: segments.isEmpty
                    ? null
                    : () => _copy(context, segments),
              ),
              PopupMenuButton<_Action>(
                onSelected: (action) => switch (action) {
                  _Action.transcribeAgain => runTranscription(
                    context,
                    ref,
                    recording,
                  ),
                  _Action.rename => _rename(context, ref),
                  _Action.delete => _delete(context, ref),
                },
                itemBuilder: (_) => [
                  if (done)
                    PopupMenuItem(
                      value: _Action.transcribeAgain,
                      child: Text(l10n.transcribeAgain),
                    ),
                  PopupMenuItem(
                    value: _Action.rename,
                    child: Text(l10n.rename),
                  ),
                  PopupMenuItem(
                    value: _Action.delete,
                    child: Text(l10n.delete),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: !done
              ? Center(
                  child: FilledButton(
                    onPressed: recording.status == RecordingStatus.running
                        ? null
                        : () => runTranscription(context, ref, recording),
                    child: Text(l10n.transcribe),
                  ),
                )
              : segments.isEmpty
              ? Center(child: Text(l10n.noSpeech))
              : SelectionArea(
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: segments.length,
                    itemBuilder: (context, index) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 72,
                            child: Text(
                              formatTimestamp(
                                Duration(milliseconds: segments[index].startMs),
                              ),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          Expanded(child: Text(segments[index].content)),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget? _timing(AppLocalizations l10n) {
    final duration = recording.durationMs;
    final taken = recording.timeTakenMs;
    if (duration == null || taken == null) return null;
    String seconds(int ms) => (ms / 1000).toStringAsFixed(1);
    return Text(l10n.timing(seconds(duration), seconds(taken)));
  }

  Future<void> _copy(BuildContext context, List<Segment> segments) async {
    final messenger = ScaffoldMessenger.of(context);
    final copied = AppLocalizations.of(context).copied;
    await Clipboard.setData(
      ClipboardData(text: segments.map((s) => s.content).join('\n')),
    );
    messenger.showSnackBar(SnackBar(content: Text(copied)));
  }
}

String recordingStatusText(AppLocalizations l10n, Recording recording) =>
    switch (recording.status) {
      RecordingStatus.running => l10n.transcribing,
      RecordingStatus.failed => l10n.transcriptionFailed,
      RecordingStatus.recording ||
      RecordingStatus.pending => l10n.notTranscribed,
      RecordingStatus.done => '',
    };

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.title});

  final String title;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _controller = TextEditingController(text: widget.title);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.rename),
      content: TextField(
        controller: _controller,
        autofocus: true,
        onSubmitted: (text) => Navigator.pop(context, text),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
