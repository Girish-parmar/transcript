import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/format.dart';
import '../../../data/database/database.dart';

/// One line of a transcript. Tapping it plays the audio from there.
class TranscriptLine extends StatefulWidget {
  const TranscriptLine({
    required this.segment,
    required this.current,
    required this.onPlay,
    super.key,
  });

  final Segment segment;

  /// This line is being spoken.
  final bool current;
  final VoidCallback onPlay;

  @override
  State<TranscriptLine> createState() => _TranscriptLineState();
}

class _TranscriptLineState extends State<TranscriptLine> {
  @override
  void didUpdateWidget(TranscriptLine old) {
    super.didUpdateWidget(old);
    if (!widget.current || old.current) return;
    // Follow the speech when it runs off the bottom of the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 200),
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: widget.current
          ? theme.colorScheme.secondaryContainer
          : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: widget.onPlay,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 64,
                child: Text(
                  _startTime(widget.segment),
                  style: theme.textTheme.bodySmall,
                ),
              ),
              Expanded(child: Text(widget.segment.content)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A line that can be corrected. Saves shortly after typing stops.
class EditableTranscriptLine extends StatefulWidget {
  const EditableTranscriptLine({
    required this.segment,
    required this.current,
    required this.onPlay,
    required this.onSave,
    super.key,
  });

  final Segment segment;
  final bool current;
  final VoidCallback onPlay;
  final ValueChanged<String> onSave;

  @override
  State<EditableTranscriptLine> createState() => _EditableTranscriptLineState();
}

class _EditableTranscriptLineState extends State<EditableTranscriptLine> {
  late final _controller = TextEditingController(text: widget.segment.content);
  late String _saved = widget.segment.content;
  Timer? _timer;

  void _save() {
    _timer?.cancel();
    if (_controller.text == _saved) return;
    _saved = _controller.text;
    widget.onSave(_saved);
  }

  @override
  void dispose() {
    _save();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: TextButton(
              onPressed: widget.onPlay,
              child: Text(_startTime(widget.segment)),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              maxLines: null,
              decoration: InputDecoration(
                isDense: true,
                border: const OutlineInputBorder(),
                filled: widget.current,
              ),
              onChanged: (_) {
                _timer?.cancel();
                _timer = Timer(const Duration(milliseconds: 500), _save);
              },
            ),
          ),
        ],
      ),
    );
  }
}

String _startTime(Segment segment) =>
    formatTimestamp(Duration(milliseconds: segment.startMs));
