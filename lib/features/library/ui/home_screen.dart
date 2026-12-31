import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../app/format.dart';
import '../../../app/router.dart';
import '../../../data/database/database.dart';
import '../../../data/database/recording_repository.dart';
import '../../../data/text/roman.dart';
import '../../../l10n/app_localizations.dart';
import '../../importer/logic/audio_source.dart';
import '../../player/logic/playback_controller.dart';
import '../../settings/logic/settings.dart';
import '../../settings/ui/language_pickers.dart';
import '../../transcript/ui/transcript_screen.dart';
import '../../transcription/logic/transcription_controller.dart';
import '../../transcription/ui/run_transcription.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _wideLayout = 840.0;

  /// The recording shown beside the list; the newest if null.
  int? _selected;

  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _wide => MediaQuery.sizeOf(context).width >= _wideLayout;

  void _open(int id) {
    if (_wide) {
      setState(() => _selected = id);
    } else {
      context.push(Routes.transcript(id));
    }
  }

  Future<void> _record() async {
    // The microphone would pick up the sound.
    ref.invalidate(playbackControllerProvider);
    final recording = await context.push<Recording>(Routes.record);
    if (recording != null) await _transcribe(recording);
  }

  Future<void> _import() async {
    final audio = await ref.read(audioPickerProvider)();
    if (audio == null) return;
    await _addFile(
      audio.name,
      p.extension(audio.name),
      RecordingSource.file,
      (target) => File(audio.path).copy(target.path),
    );
  }

  Future<void> _addFile(
    String title,
    String extension,
    RecordingSource source,
    Future<void> Function(File target) copy,
  ) async {
    final repository = ref.read(recordingRepositoryProvider);
    final Recording recording;
    try {
      recording = await repository.import(title, extension, source, copy);
    } on FileSystemException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).copyFailed)),
        );
      }
      return;
    }
    final outcome = await _transcribe(recording);
    // There is no point in keeping a file that cannot be played.
    if (outcome == TranscriptionOutcome.unsupportedAudio) {
      await repository.delete(recording);
    }
  }

  Future<TranscriptionOutcome?> _transcribe(Recording recording) async {
    if (!mounted) return null;
    final outcome = await runTranscription(context, ref, recording);
    if (mounted && outcome == TranscriptionOutcome.done) _open(recording.id);
    return outcome;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final recordings = ref.watch(recordingsProvider).value;
    final shown =
        recordings?.where((r) => r.id == _selected).firstOrNull ??
        recordings?.firstOrNull;
    final query = _search.text.trim();
    final matches = query.isEmpty
        ? [
            for (final recording in recordings ?? <Recording>[])
              (recording: recording, line: null, roman: null),
          ]
        : ref.watch(searchProvider(query)).value;
    final list = _buildList(
      l10n,
      matches,
      _wide ? shown : null,
      empty: recordings?.isEmpty ?? false,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          IconButton(
            tooltip: l10n.settings,
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push(Routes.settings),
          ),
        ],
      ),
      body: !_wide
          ? list
          : Row(
              children: [
                SizedBox(width: 380, child: list),
                const VerticalDivider(width: 1),
                Expanded(
                  child: shown == null
                      ? Center(child: Text(l10n.selectTranscript))
                      : TranscriptView(
                          key: ValueKey(shown.id),
                          recording: shown,
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildList(
    AppLocalizations l10n,
    List<SearchMatch>? matches,
    Recording? selected, {
    required bool empty,
  }) {
    final count = matches?.length ?? 0;
    final script = ref.watch(settingsProvider.select((s) => s.script));
    return ListView.builder(
      // The keyboard would cover the search results.
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.all(16),
      // The controls come first, then one row for each recording.
      itemCount: count + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return _buildControls(
            l10n,
            empty: empty,
            noMatches: matches?.isEmpty ?? false,
          );
        }
        final (:recording, line: original, :roman) = matches![index - 1];
        final line = script == HindiScript.roman && original != null
            ? roman ?? toRoman(original)
            : original;
        return ListTile(
          title: Text(recording.title),
          subtitle: Text(
            [_describe(l10n, recording), ?line].join('\n'),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          selected: recording.id == selected?.id,
          onTap: () => _open(recording.id),
        );
      },
    );
  }

  String _describe(AppLocalizations l10n, Recording recording) {
    final locale = Localizations.localeOf(context).toString();
    return [
      DateFormat.yMMMd(locale).add_jm().format(recording.createdAt),
      if (recording.durationMs case final duration?)
        formatTimestamp(Duration(milliseconds: duration)),
      if (recording.status != RecordingStatus.done)
        recordingStatusText(l10n, recording),
    ].join(' · ');
  }

  Widget _buildControls(
    AppLocalizations l10n, {
    required bool empty,
    required bool noMatches,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: _record,
              icon: const Icon(Icons.mic),
              label: Text(l10n.record),
            ),
            FilledButton.tonalIcon(
              onPressed: _import,
              icon: const Icon(Icons.audio_file_outlined),
              label: Text(l10n.importAudio),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const SpeechLanguagePicker(),
        const SizedBox(height: 16),
        Text(l10n.trySample),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final sample in AudioSample.values)
              ActionChip(
                label: Text(_sampleName(l10n, sample)),
                onPressed: () => _addFile(
                  _sampleName(l10n, sample),
                  p.extension(sample.fileName),
                  RecordingSource.sample,
                  sample.copyTo,
                ),
              ),
          ],
        ),
        const Divider(height: 32),
        if (!empty)
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: l10n.search,
              isDense: true,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: l10n.clearSearch,
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(_search.clear),
                    ),
            ),
          ),
        if (empty || noMatches)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(
              child: Text(empty ? l10n.noTranscripts : l10n.noMatches),
            ),
          ),
      ],
    );
  }

  String _sampleName(AppLocalizations l10n, AudioSample sample) =>
      switch (sample) {
        AudioSample.hindi => l10n.sampleHindi,
        AudioSample.english => l10n.sampleEnglish,
        AudioSample.mixed => l10n.sampleMixed,
      };
}
