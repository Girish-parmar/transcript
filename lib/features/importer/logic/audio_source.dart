import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef PickedAudio = ({String name, String path});

/// Asks the user for an audio file. Returns null if they cancel. Replaced in
/// tests.
final audioPickerProvider = Provider<Future<PickedAudio?> Function()>(
  (ref) => () async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'MP3, M4A, WAV',
          extensions: ['mp3', 'm4a', 'wav'],
          mimeTypes: [
            'audio/mpeg',
            'audio/mp4',
            'audio/x-m4a',
            'audio/m4a',
            'audio/wav',
            'audio/x-wav',
            'audio/vnd.wave',
          ],
        ),
      ],
    );
    return file == null ? null : (name: file.name, path: file.path);
  },
);

/// Short clips bundled with the app. Credits are in assets/samples/README.md.
enum AudioSample {
  hindi('hindi.mp3'),
  english('english.m4a'),
  mixed('mixed.wav');

  const AudioSample(this.fileName);

  final String fileName;

  Future<void> copyTo(File target) async {
    final data = await rootBundle.load('assets/samples/$fileName');
    await target.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
  }
}
