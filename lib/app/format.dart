/// Formats as 1:05, or 1:02:05 from one hour on.
String formatTimestamp(Duration time) {
  String two(int value) => value.toString().padLeft(2, '0');
  final minutes = time.inMinutes % 60;
  final seconds = two(time.inSeconds % 60);
  return time.inHours > 0
      ? '${time.inHours}:${two(minutes)}:$seconds'
      : '$minutes:$seconds';
}
