import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'transcript_file.dart';

/// Hands files to the rest of the device. Replaced in tests.
abstract interface class FileExporter {
  /// Asks where to save. Returns false if the user cancels.
  Future<bool> save(TranscriptFile file);

  bool get canShare;

  /// Opens the list of apps to send the file to.
  Future<void> share(TranscriptFile file);
}

final fileExporterProvider = Provider<FileExporter>(
  (ref) => Platform.isAndroid ? const _AndroidExporter() : const _Exporter(),
);

class _AndroidExporter implements FileExporter {
  const _AndroidExporter();

  static const _channel = MethodChannel('transcript/save_file');

  @override
  Future<bool> save(TranscriptFile file) async =>
      await _channel.invokeMethod<bool>('save', {
        'name': file.name,
        'mimeType': file.format.mimeType,
        'bytes': file.bytes,
      }) ??
      false;

  @override
  bool get canShare => true;

  @override
  Future<void> share(TranscriptFile file) async {
    final cache = await getTemporaryDirectory();
    final folder = Directory(p.join(cache.path, 'shared'));
    // The other app may still be reading the file after this returns, so the
    // previous one is removed now instead.
    if (await folder.exists()) await folder.delete(recursive: true);
    await folder.create();
    final copy = File(p.join(folder.path, file.name));
    await copy.writeAsBytes(file.bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(copy.path, mimeType: file.format.mimeType)]),
    );
  }
}

class _Exporter implements FileExporter {
  const _Exporter();

  @override
  Future<bool> save(TranscriptFile file) async {
    final extension = file.format.extension;
    final location = await getSaveLocation(
      suggestedName: file.name,
      acceptedTypeGroups: [
        XTypeGroup(label: extension.toUpperCase(), extensions: [extension]),
      ],
    );
    if (location == null) return false;
    await File(withExtension(location.path, extension))
        .writeAsBytes(file.bytes, flush: true);
    return true;
  }

  @override
  bool get canShare => false;

  @override
  Future<void> share(TranscriptFile file) => throw UnsupportedError('share');
}

/// Adds the extension if the user left it out. Windows only asks about
/// replacing the exact name that was typed, so an existing file is not touched.
String withExtension(String path, String extension) {
  if (p.extension(path).toLowerCase() == '.$extension') return path;
  var result = '$path.$extension';
  for (var i = 2; File(result).existsSync(); i++) {
    result = '$path ($i).$extension';
  }
  return result;
}
