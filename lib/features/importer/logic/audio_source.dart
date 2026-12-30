import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef PickedAudio = ({String name, Uint8List bytes});

/// Asks the user for a WAV file. Returns null if they cancel. Replaced in tests.
final audioPickerProvider = Provider<Future<PickedAudio?> Function()>(
  (ref) => () async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'WAV',
          extensions: ['wav'],
          mimeTypes: ['audio/wav', 'audio/x-wav', 'audio/vnd.wave'],
        ),
      ],
    );
    if (file == null) return null;
    return (name: file.name, bytes: await file.readAsBytes());
  },
);

/// Short clips bundled with the app. Credits are in assets/samples/README.md.
enum AudioSample {
  hindi('hindi.wav'),
  english('english.wav'),
  mixed('mixed.wav');

  const AudioSample(this.fileName);

  final String fileName;

  Future<Uint8List> load() async =>
      (await rootBundle.load('assets/samples/$fileName')).buffer.asUint8List();
}
