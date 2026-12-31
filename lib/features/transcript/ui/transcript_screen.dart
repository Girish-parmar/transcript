import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:whisper_engine/whisper_engine.dart';

import '../../../data/database/database.dart';
import '../../../data/database/recording_repository.dart';
import '../../../data/text/roman.dart';
import '../../../l10n/app_localizations.dart';
import '../../export/logic/transcript_file.dart';
import '../../export/ui/export_dialog.dart';
import '../../player/logic/playback_controller.dart';
import '../../player/ui/player_bar.dart';
import '../../settings/logic/settings.dart';
import '../../transcription/ui/run_transcription.dart';
import 'transcript_line.dart';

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

enum _Action { copy, script, transcribeAgain, rename, delete }

/// The text of a recording. Also shown beside the list in wide windows.
class TranscriptView extends ConsumerStatefulWidget {
  const TranscriptView({required this.recording, this.onDeleted, super.key});

  final Recording recording;
  final VoidCallback? onDeleted;

  @override
  ConsumerState<TranscriptView> createState() => _TranscriptViewState();
}

class _TranscriptViewState extends ConsumerState<TranscriptView> {
  bool _editing = false;

  Recording get recording => widget.recording;

  Future<bool> _confirm({
    required String title,
    required String content,
    required String action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _transcribeAgain() async {
    final l10n = AppLocalizations.of(context);
    if (recording.edited &&
        !await _confirm(
          title: l10n.replaceEditsQuestion,
          content: l10n.replaceEditsExplanation,
          action: l10n.transcribeAgain,
        )) {
      return;
    }
    if (mounted) await runTranscription(context, ref, recording);
  }

  Future<void> _rename() async {
    final title = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(title: recording.title),
    );
    if (title == null || title.trim().isEmpty) return;
    await ref
        .read(recordingRepositoryProvider)
        .rename(recording.id, title.trim());
  }

  Future<void> _delete() async {
    final l10n = AppLocalizations.of(context);
    final repository = ref.read(recordingRepositoryProvider);
    final player = ref.read(playbackControllerProvider(recording.id).notifier);
    if (!await _confirm(
      title: l10n.deleteQuestion(recording.title),
      content: l10n.deleteExplanation,
      action: l10n.delete,
    )) {
      return;
    }
    await player.release();
    if (mounted) widget.onDeleted?.call();
    await repository.delete(recording);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final originals = ref.watch(segmentsProvider(recording.id)).value ?? [];
    final script = ref.watch(settingsProvider.select((s) => s.script));
    final segments = [for (final line in originals) line.inScript(script)];
    final hindi = originals.any((line) => hasDevanagari(line.content));
    final lines = _editing
        ? segments
        : [
            for (final segment in segments)
              if (segment.content.trim().isNotEmpty) segment,
          ];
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
            children: _editing
                ? [
                    FilledButton(
                      onPressed: () => setState(() => _editing = false),
                      child: Text(l10n.done),
                    ),
                  ]
                : _buildActions(l10n, segments, lines, hindi ? script : null),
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
              : lines.isEmpty
              ? Center(child: Text(l10n.noSpeech))
              : _editing
              ? _buildLines(lines, originals, script)
              : SelectionArea(child: _buildLines(lines, originals, script)),
        ),
        PlayerBar(recording: recording),
      ],
    );
  }

  List<Widget> _buildActions(
    AppLocalizations l10n,
    List<Segment> segments,
    List<Segment> lines,
    HindiScript? script,
  ) {
    final done = recording.status == RecordingStatus.done;
    return [
      IconButton(
        tooltip: l10n.edit,
        icon: const Icon(Icons.edit_outlined),
        onPressed: done && segments.isNotEmpty
            ? () => setState(() => _editing = true)
            : null,
      ),
      IconButton(
        tooltip: l10n.export,
        icon: const Icon(Icons.share_outlined),
        onPressed: lines.isEmpty
            ? null
            : () => showDialog<void>(
                context: context,
                builder: (_) =>
                    ExportDialog(title: recording.title, lines: lines),
              ),
      ),
      PopupMenuButton<_Action>(
        onSelected: (action) => switch (action) {
          _Action.copy => _copy(lines),
          _Action.script =>
            ref
                .read(settingsProvider.notifier)
                .setScript(
                  script == HindiScript.roman
                      ? HindiScript.devanagari
                      : HindiScript.roman,
                ),
          _Action.transcribeAgain => _transcribeAgain(),
          _Action.rename => _rename(),
          _Action.delete => _delete(),
        },
        itemBuilder: (_) => [
          if (lines.isNotEmpty)
            PopupMenuItem(value: _Action.copy, child: Text(l10n.copy)),
          if (script != null)
            PopupMenuItem(
              value: _Action.script,
              child: Text(
                script == HindiScript.roman
                    ? l10n.showDevanagari
                    : l10n.showRoman,
              ),
            ),
          if (done)
            PopupMenuItem(
              value: _Action.transcribeAgain,
              child: Text(l10n.transcribeAgain),
            ),
          PopupMenuItem(value: _Action.rename, child: Text(l10n.rename)),
          PopupMenuItem(value: _Action.delete, child: Text(l10n.delete)),
        ],
      ),
    ];
  }

  Widget _buildLines(
    List<Segment> lines,
    List<Segment> originals,
    HindiScript script,
  ) {
    final provider = playbackControllerProvider(recording.id);
    final repository = ref.read(recordingRepositoryProvider);
    final current = ref.watch(
      provider.select((state) => _currentLine(lines, state)),
    );
    return ListView.builder(
      padding: const EdgeInsets.all(8),
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final segment = lines[index];
        void play() => ref
            .read(provider.notifier)
            .playFrom(Duration(milliseconds: segment.startMs));
        return _editing
            ? EditableTranscriptLine(
                key: ValueKey((segment.id, script)),
                segment: segment,
                current: index == current,
                onPlay: play,
                // While editing, no line is left out.
                onSave: (text) =>
                    repository.editSegment(originals[index], text, script),
              )
            : TranscriptLine(
                key: ValueKey(segment.id),
                segment: segment,
                current: index == current,
                onPlay: play,
              );
      },
    );
  }

  /// The last line that has started, or null if playback has not.
  static int? _currentLine(List<Segment> lines, PlaybackState state) {
    if (!state.playing && state.position == Duration.zero) return null;
    // Players can report slightly less than the position they were sent to.
    final position = state.position.inMilliseconds + 100;
    final index = lines.lastIndexWhere((line) => line.startMs <= position);
    return index < 0 ? null : index;
  }

  Widget? _timing(AppLocalizations l10n) {
    final duration = recording.durationMs;
    final taken = recording.timeTakenMs;
    if (duration == null || taken == null) return null;
    String seconds(int ms) => (ms / 1000).toStringAsFixed(1);
    return Text(l10n.timing(seconds(duration), seconds(taken)));
  }

  Future<void> _copy(List<Segment> segments) async {
    final messenger = ScaffoldMessenger.of(context);
    final copied = AppLocalizations.of(context).copied;
    await Clipboard.setData(ClipboardData(text: plainText(segments)));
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
