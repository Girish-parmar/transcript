import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:transcript/data/models/model_store.dart';
import 'package:transcript/data/models/speech_model.dart';

void main() {
  const model = SpeechModel.fast;
  final content = List.generate(200000, (i) => i % 251);
  late Directory directory;
  late HttpServer server;
  late ModelStore store;
  late Uri source;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('models');
    store = ModelStore(directory);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    source = Uri.parse('http://127.0.0.1:${server.port}/model');
  });

  tearDown(() async {
    await server.close(force: true);
    await directory.delete(recursive: true);
  });

  void serve(FutureOr<void> Function(HttpResponse) reply) =>
      server.listen((request) => reply(request.response));

  test('keeps a file whose checksum matches', () async {
    serve((response) => (response..add(content)).close());
    await store.download(
      model,
      source: source,
      sha256: sha256.convert(content).toString(),
    );
    expect(store.isReady(model), isTrue);
    expect(store.fileFor(model).readAsBytesSync(), content);

    await store.delete(model);
    expect(store.isReady(model), isFalse);
  });

  test('discards a file whose checksum is wrong', () async {
    serve((response) => (response..add(content)).close());
    await expectLater(
      store.download(model, source: source),
      throwsA(isA<ModelDownloadException>()),
    );
    expect(store.isReady(model), isFalse);
    expect(directory.listSync(), isEmpty);
  });

  test('fails on a server error', () async {
    serve((response) => (response..statusCode = 503).close());
    await expectLater(
      store.download(model, source: source),
      throwsA(isA<ModelDownloadException>()),
    );
    expect(directory.listSync(), isEmpty);
  });

  test('stops and cleans up when cancelled', () async {
    serve((response) async {
      response.add(content);
      await response.flush(); // Never finishes, like a stalled connection.
    });
    final cancel = Completer<void>();
    final download = expectLater(
      store.download(
        model,
        source: source,
        cancelled: cancel.future,
        onProgress: (_) {
          if (!cancel.isCompleted) cancel.complete();
        },
      ),
      throwsA(isA<ModelDownloadException>()),
    );
    await download.timeout(const Duration(seconds: 10));
    expect(directory.listSync(), isEmpty);
  });

  for (final answered in [false, true]) {
    test('gives up on a server that goes silent '
        '${answered ? 'midway' : 'before answering'}', () async {
      serve((response) async {
        if (!answered) return;
        response.add(content);
        await response.flush();
      });
      await expectLater(
        store
            .download(
              model,
              source: source,
              patience: const Duration(milliseconds: 500),
            )
            .timeout(const Duration(seconds: 10)),
        throwsA(isA<ModelDownloadException>()),
      );
      expect(directory.listSync(), isEmpty);
    });
  }
}
