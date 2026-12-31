import 'dart:io';
import 'dart:typed_data';

import 'package:audio_decoder/audio_decoder.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:transcript/data/database/database.dart';
import 'package:transcript/data/database/recording_repository.dart';
import 'package:transcript/data/text/roman.dart';
import 'package:whisper_engine/whisper_engine.dart';

TranscriptionResult result(List<String> lines) => TranscriptionResult(
  language: SpokenLanguage.hindi,
  segments: [
    for (final (i, line) in lines.indexed)
      TranscriptSegment(
        start: Duration(seconds: i),
        end: Duration(seconds: i + 1),
        text: line,
      ),
  ],
);

void main() {
  late Directory directory;
  late AppDatabase database;
  late RecordingRepository repository;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('audio');
    database = AppDatabase(NativeDatabase.memory(setup: addTextFunctions));
    repository = RecordingRepository(database, directory);
  });
  tearDown(() async {
    await database.close();
    directory.deleteSync(recursive: true);
  });

  Future<Recording> add() => repository.import(
    'talk.mp3',
    '.mp3',
    RecordingSource.file,
    (target) => target.writeAsString('audio'),
  );

  Future<void> save(Recording recording, List<String> lines) =>
      repository.saveTranscript(
        recording.id,
        result(lines),
        model: 'accurate',
        timeTaken: const Duration(seconds: 3),
      );

  Future<List<String>> lines(Recording recording) async => [
    for (final s in await repository.watchSegments(recording.id).first)
      s.content,
  ];

  test('keeps a copy of an imported file', () async {
    final recording = await add();
    expect(repository.audioFile(recording).readAsStringSync(), 'audio');
    expect(
      (await repository.find(recording.id))!.status,
      RecordingStatus.pending,
    );
  });

  test('leaves nothing behind when copying fails', () async {
    await expectLater(
      repository.import('a', '.mp3', RecordingSource.file, (target) async {
        await target.writeAsString('half');
        throw const FileSystemException('full');
      }),
      throwsA(isA<FileSystemException>()),
    );
    expect(await repository.watchAll().first, isEmpty);
    expect(directory.listSync(), isEmpty);
  });

  test('a new transcript replaces the old one', () async {
    final recording = await add();
    await save(recording, ['एक', 'दो']);
    await save(recording, ['तीन']);
    expect(await lines(recording), ['तीन']);
    final saved = (await repository.find(recording.id))!;
    expect(saved.status, RecordingStatus.done);
    expect(saved.language, SpokenLanguage.hindi);
    expect(saved.timeTakenMs, 3000);
  });

  test('deleting removes the audio and only its own transcript', () async {
    final first = await add();
    final second = await add();
    await save(first, ['एक']);
    await save(second, ['दो']);
    await repository.delete(first);
    expect(repository.audioFile(first).existsSync(), isFalse);
    expect(await lines(first), isEmpty);
    expect(await lines(second), ['दो']);
  });

  test('lists newest first', () async {
    final first = await add();
    final second = await add();
    expect(
      [for (final r in await repository.watchAll().first) r.id],
      [second.id, first.id],
    );
  });

  test('search looks in titles and text', () async {
    final first = await add();
    final second = await add();
    await save(first, ['आज मौसम अच्छा है', '100% Sure', 'sure again']);
    await repository.rename(second.id, 'Team_meeting');
    Future<List<(int, String?)>> search(String text) async => [
      for (final match in await repository.search(text).first)
        (match.recording.id, match.line),
    ];

    expect(await search('मौसम'), [(first.id, 'आज मौसम अच्छा है')]);
    expect(await search('SURE'), [(first.id, '100% Sure')]);
    expect(await search('team'), [(second.id, null)]);
    // Special characters mean themselves.
    expect(await search('0%'), [(first.id, '100% Sure')]);
    expect(await search('m_m'), [(second.id, null)]);
    for (final text in ['%', '_', '!', "'", r'\']) {
      expect(await search('x$text'), isEmpty);
    }
    expect(await search('m%g'), isEmpty);
  });

  test('search finds Hindi typed in Roman letters', () async {
    final recording = await add();
    await save(recording, ['मुझे काम है', 'कल मीटिंग है']);
    Future<SearchMatch?> search(String text) async =>
        (await repository.search(text).first).firstOrNull;
    expect((await search('Meeting'))!.line, 'कल मीटिंग है');
    expect((await search('kaam'))!.line, 'मुझे काम है');

    final line = (await repository.watchSegments(recording.id).first).first;
    await repository.editSegment(line, 'mujhe kam h', HindiScript.roman);
    expect((await search('kam h'))!.roman, 'mujhe kam h');
    expect((await search('काम'))!.line, 'मुझे काम है');
  });

  test('corrections in each script', () async {
    final recording = await add();
    await save(recording, ['नमस्ते', 'hello']);
    Future<List<(String, String?)>> stored() async => [
      for (final s in await repository.watchSegments(recording.id).first)
        (s.content, s.roman),
    ];
    final [hindi, english] = await repository.watchSegments(recording.id).first;
    await repository.editSegment(hindi, 'namastey', HindiScript.roman);
    // There is nothing to keep apart in a line without Devanagari.
    await repository.editSegment(english, 'Hello', HindiScript.roman);
    expect(await stored(), [('नमस्ते', 'namastey'), ('Hello', null)]);
    // The old Roman spelling no longer matches a corrected original.
    await repository.editSegment(hindi, 'नमस्कार');
    expect(await stored(), [('नमस्कार', null), ('Hello', null)]);
  });

  test('data survives closing the app', () async {
    final file = File('${directory.path}/test.sqlite');
    var stored = AppDatabase(NativeDatabase(file, setup: addTextFunctions));
    var saved = RecordingRepository(stored, directory);
    final recording = await saved.import(
      'a',
      '.mp3',
      RecordingSource.file,
      (target) => target.writeAsString('audio'),
    );
    await saved.saveTranscript(
      recording.id,
      result(['नमस्ते']),
      model: 'accurate',
      timeTaken: Duration.zero,
    );
    await stored.close();

    stored = AppDatabase(NativeDatabase(file, setup: addTextFunctions));
    saved = RecordingRepository(stored, directory);
    await saved.recover();
    expect((await saved.watchAll().first).single.title, 'a');
    expect(
      (await saved.watchSegments(recording.id).first).single.content,
      'नमस्ते',
    );
    await stored.close();
  });

  for (final version in [1, 2]) {
    test('recordings survive an update from database $version', () async {
      final file = File('${directory.path}/old.sqlite');
      // The tables exactly as version 0.1.0 created them.
      final old = sqlite3.open(file.path)
        ..execute('''
        CREATE TABLE recordings (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
          audio_file TEXT NOT NULL, source TEXT NOT NULL, status TEXT NOT NULL,
          created_at INTEGER NOT NULL, duration_ms INTEGER NULL,
          language TEXT NULL, model TEXT NULL, time_taken_ms INTEGER NULL);
        CREATE TABLE segments (
          id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          recording_id INTEGER NOT NULL
            REFERENCES recordings (id) ON DELETE CASCADE,
          start_ms INTEGER NOT NULL, end_ms INTEGER NOT NULL,
          content TEXT NOT NULL);
        CREATE INDEX segments_by_recording ON segments (recording_id, start_ms);
        INSERT INTO recordings VALUES
          (1, 'Old', 'a.wav', 'microphone', 'done', 0, 1000, 'hindi', 'fast', 5);
        INSERT INTO segments VALUES (1, 1, 0, 1000, 'नमस्ते');
        PRAGMA user_version = 1;
      ''');
      // Version 0.2.0 and 0.3.0 had one more column.
      if (version == 2) {
        old
          ..execute(
            'ALTER TABLE recordings ADD COLUMN edited INTEGER NOT NULL DEFAULT 0',
          )
          ..execute('PRAGMA user_version = 2');
      }
      old.close();
      final updated = AppDatabase(
        NativeDatabase(file, setup: addTextFunctions),
      );
      addTearDown(updated.close);
      final saved = RecordingRepository(updated, directory);
      final recording = (await saved.watchAll().first).single;
      expect(recording.title, 'Old');
      expect(recording.edited, isFalse);
      final line = (await saved.watchSegments(1).first).single;
      await saved.editSegment(line, 'नमस्कार');
      expect((await saved.watchSegments(1).first).single.content, 'नमस्कार');
      expect((await saved.find(1))!.edited, isTrue);
    });
  }

  group('after a crash', () {
    Future<Recording> interrupted(
      RecordingSource source,
      List<int>? bytes,
    ) async {
      final recording = await repository.create(
        title: 'a',
        extension: '.wav',
        source: source,
      );
      if (bytes != null) {
        repository.audioFile(recording).writeAsBytesSync(bytes);
      }
      return recording;
    }

    test('a recording without a header becomes readable', () async {
      final recording = await interrupted(RecordingSource.microphone, [
        ...Uint8List(44),
        0,
        64,
      ]);
      expect(await repository.watchAll().first, isEmpty);
      await repository.recover();
      final saved = (await repository.watchAll().first).single;
      expect(saved.status, RecordingStatus.pending);
      expect(readWav(repository.audioFile(recording).readAsBytesSync()), [0.5]);
    });

    test('empty recordings and half-copied files are removed', () async {
      await interrupted(RecordingSource.microphone, null);
      await interrupted(RecordingSource.microphone, Uint8List(44));
      await interrupted(RecordingSource.file, 'ID3 half'.codeUnits);
      await repository.recover();
      expect(await repository.watchAll().first, isEmpty);
      expect(directory.listSync(), isEmpty);
    });

    test('interrupted transcription can be started again', () async {
      final fresh = await add();
      final repeated = await add();
      await save(repeated, ['एक']);
      await repository.setStatus(fresh.id, RecordingStatus.running);
      await repository.setStatus(repeated.id, RecordingStatus.running);
      await repository.recover();
      expect(
        (await repository.find(fresh.id))!.status,
        RecordingStatus.pending,
      );
      expect(
        (await repository.find(repeated.id))!.status,
        RecordingStatus.done,
      );
      expect(await lines(repeated), ['एक']);
    });
  });
}
