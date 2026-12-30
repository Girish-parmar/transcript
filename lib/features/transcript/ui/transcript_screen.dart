import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:whisper_engine/whisper_engine.dart';

import '../../../l10n/app_localizations.dart';
import '../../transcription/logic/transcription_controller.dart';

/// One transcript on its own page, for narrow windows.
class TranscriptScreen extends ConsumerWidget {
  const TranscriptScreen({required this.index, super.key});

  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transcripts = ref.watch(
      transcriptionControllerProvider.select((s) => s.transcripts),
    );
    final transcript = transcripts.elementAtOrNull(index);
    return Scaffold(
      appBar: AppBar(title: Text(transcript?.title ?? '')),
      body: transcript == null
          ? Center(child: Text(AppLocalizations.of(context).noTranscripts))
          : TranscriptView(transcript: transcript),
    );
  }
}

/// The text of a transcript. Also shown beside the list in wide windows.
class TranscriptView extends StatelessWidget {
  const TranscriptView({required this.transcript, super.key});

  final Transcript transcript;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final segments = transcript.result.segments;
    String seconds(Duration time) =>
        (time.inMilliseconds / 1000).toStringAsFixed(1);
    final language = switch (transcript.result.language) {
      SpokenLanguage.hindi => l10n.hindi,
      SpokenLanguage.english => l10n.english,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text(language),
          subtitle: Text(
            l10n.timing(
              seconds(transcript.audioLength),
              seconds(transcript.timeTaken),
            ),
          ),
          trailing: IconButton(
            tooltip: l10n.copy,
            icon: const Icon(Icons.copy),
            onPressed: segments.isEmpty
                ? null
                : () async {
                    await Clipboard.setData(
                      ClipboardData(text: transcript.text),
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(l10n.copied)));
                  },
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: segments.isEmpty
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
                              formatTimestamp(segments[index].start),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                          Expanded(child: Text(segments[index].text)),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

/// Formats as 1:05, or 1:02:05 from one hour on.
String formatTimestamp(Duration time) {
  String two(int value) => value.toString().padLeft(2, '0');
  final minutes = time.inMinutes % 60;
  final seconds = two(time.inSeconds % 60);
  return time.inHours > 0
      ? '${time.inHours}:${two(minutes)}:$seconds'
      : '$minutes:$seconds';
}
