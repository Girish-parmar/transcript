import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../data/models/model_controller.dart';
import '../../../l10n/app_localizations.dart';
import '../../importer/logic/audio_source.dart';
import '../../settings/logic/settings.dart';
import '../../settings/ui/language_pickers.dart';
import '../../transcript/ui/transcript_screen.dart';
import '../../transcription/logic/transcription_controller.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _wideLayout = 840.0;

  int _selected = 0;

  void _showMessage(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _import() async {
    final audio = await ref.read(audioPickerProvider)();
    if (audio != null) await _transcribe(audio.name, audio.bytes);
  }

  Future<void> _transcribe(String title, Uint8List bytes) async {
    if (!mounted) return;
    // The model can be deleted in Settings after setup.
    final model = ref.read(settingsProvider).model;
    if (!ref.read(modelControllerProvider).ready.contains(model)) {
      context.push(Routes.settings);
      return;
    }

    final router = GoRouter.of(context);
    final wide = MediaQuery.sizeOf(context).width >= _wideLayout;
    final before = ref.read(transcriptionControllerProvider).transcripts.length;
    router.push(Routes.progress);
    final failure = await ref
        .read(transcriptionControllerProvider.notifier)
        .transcribe(title, bytes);
    if (!mounted) return;
    router.go(Routes.home);

    final l10n = AppLocalizations.of(context);
    if (failure != null) {
      _showMessage(switch (failure) {
        TranscriptionFailure.unsupportedAudio => l10n.unsupportedAudio,
        TranscriptionFailure.modelLoad => l10n.modelLoadFailed,
        TranscriptionFailure.transcription => l10n.transcriptionFailed,
      });
    } else if (ref.read(transcriptionControllerProvider).transcripts.length >
        before) {
      setState(() => _selected = 0);
      if (!wide) router.push(Routes.transcript(0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final transcripts = ref.watch(
      transcriptionControllerProvider.select((s) => s.transcripts),
    );
    final wide = MediaQuery.sizeOf(context).width >= _wideLayout;
    final list = _buildList(l10n, transcripts, wide);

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
      body: !wide
          ? list
          : Row(
              children: [
                SizedBox(width: 380, child: list),
                const VerticalDivider(width: 1),
                Expanded(
                  child: transcripts.isEmpty
                      ? Center(child: Text(l10n.selectTranscript))
                      : TranscriptView(transcript: transcripts[_selected]),
                ),
              ],
            ),
    );
  }

  Widget _buildList(
    AppLocalizations l10n,
    List<Transcript> transcripts,
    bool wide,
  ) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () => context.push(Routes.record),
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
                onPressed: () async =>
                    _transcribe(_sampleName(l10n, sample), await sample.load()),
              ),
          ],
        ),
        const Divider(height: 32),
        if (transcripts.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l10n.noTranscripts, textAlign: TextAlign.center),
          )
        else ...[
          Text(l10n.notSaved, style: Theme.of(context).textTheme.bodySmall),
          for (final (index, transcript) in transcripts.indexed)
            ListTile(
              title: Text(transcript.title),
              subtitle: Text(
                transcript.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              selected: wide && index == _selected,
              onTap: () {
                if (wide) {
                  setState(() => _selected = index);
                } else {
                  context.push(Routes.transcript(index));
                }
              },
            ),
        ],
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
