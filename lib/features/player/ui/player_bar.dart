import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/format.dart';
import '../../../data/database/database.dart';
import '../../../l10n/app_localizations.dart';
import '../logic/playback_controller.dart';

/// Play button, position and length of a recording.
class PlayerBar extends ConsumerStatefulWidget {
  const PlayerBar({required this.recording, super.key});

  final Recording recording;

  @override
  ConsumerState<PlayerBar> createState() => _PlayerBarState();
}

class _PlayerBarState extends ConsumerState<PlayerBar> {
  /// Where the user is dragging to, in milliseconds.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final provider = playbackControllerProvider(widget.recording.id);
    final state = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    final length =
        state.duration?.inMilliseconds ?? widget.recording.durationMs ?? 0;
    final position = min(
      _dragging ?? state.position.inMilliseconds.toDouble(),
      length.toDouble(),
    );
    String time(num ms) => formatTimestamp(Duration(milliseconds: ms.round()));

    return Material(
      elevation: 3,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (state.failed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  l10n.playbackFailed,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Row(
              children: [
                IconButton(
                  tooltip: state.playing ? l10n.pause : l10n.play,
                  iconSize: 32,
                  icon: Icon(state.playing ? Icons.pause : Icons.play_arrow),
                  onPressed: state.playing ? controller.pause : controller.play,
                ),
                Text(time(position)),
                Expanded(
                  child: Slider(
                    max: max(length, 1).toDouble(),
                    value: position,
                    semanticFormatterCallback: time,
                    onChanged: length == 0
                        ? null
                        : (value) => setState(() => _dragging = value),
                    onChangeEnd: (value) async {
                      await controller.seek(
                        Duration(milliseconds: value.round()),
                      );
                      if (mounted) setState(() => _dragging = null);
                    },
                  ),
                ),
                Text(time(length)),
                const SizedBox(width: 16),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
