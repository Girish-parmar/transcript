import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:path/path.dart' as p;

import 'speech_model.dart';

class ModelDownloadException implements Exception {
  const ModelDownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Speech models stored on this device.
///
/// A file only gets its final name after its checksum matches, so a file with
/// that name is always complete.
class ModelStore {
  ModelStore(this.directory);

  final Directory directory;

  File fileFor(SpeechModel model) =>
      File(p.join(directory.path, model.fileName));

  bool isReady(SpeechModel model) => fileFor(model).existsSync();

  /// Downloads [model], replacing any earlier copy.
  ///
  /// Gives up when the server is silent for [patience]. [source] and [sha256]
  /// exist for tests. Completing [cancelled] stops the
  /// download with a [ModelDownloadException].
  Future<void> download(
    SpeechModel model, {
    void Function(double progress)? onProgress,
    Future<void>? cancelled,
    Uri? source,
    String? sha256,
    Duration patience = const Duration(seconds: 60),
  }) async {
    await directory.create(recursive: true);
    final target = fileFor(model);
    final partial = File('${target.path}.part');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    unawaited(cancelled?.then((_) => client.close(force: true)));
    try {
      final request = await client
          .getUrl(source ?? model.url)
          .timeout(patience);
      final response = await request.close().timeout(patience);
      if (response.statusCode != HttpStatus.ok) {
        throw ModelDownloadException('Server replied ${response.statusCode}.');
      }

      final digest = _DigestSink();
      final hasher = crypto.sha256.startChunkedConversion(digest);
      var received = 0;
      final output = partial.openWrite();
      try {
        await output.addStream(
          response.timeout(patience).map((chunk) {
            hasher.add(chunk);
            received += chunk.length;
            onProgress?.call((received / model.bytes).clamp(0, 1).toDouble());
            return chunk;
          }),
        );
      } finally {
        await output.close();
      }
      hasher.close();

      if (digest.value.toString() != (sha256 ?? model.sha256)) {
        throw const ModelDownloadException('The downloaded file is damaged.');
      }
      await partial.rename(target.path);
    } on ModelDownloadException {
      rethrow;
    } on Exception catch (error) {
      throw ModelDownloadException('$error');
    } finally {
      client.close(force: true);
      if (partial.existsSync()) await partial.delete();
    }
  }

  Future<void> delete(SpeechModel model) async {
    final file = fileFor(model);
    if (file.existsSync()) await file.delete();
  }
}

class _DigestSink implements Sink<crypto.Digest> {
  late final crypto.Digest value;

  @override
  void add(crypto.Digest data) => value = data;

  @override
  void close() {}
}
