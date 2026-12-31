import 'dart:io';

import 'package:audio_decoder/audio_decoder.dart';
import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:whisper_engine/whisper_engine.dart';

import '../text/roman.dart';
import 'database.dart';

/// Set at startup, once the app's storage folder is known.
final recordingRepositoryProvider = Provider<RecordingRepository>(
  (ref) => throw UnimplementedError(
    'recordingRepositoryProvider must be overridden',
  ),
);

/// Every recording except one still being made, newest first.
final recordingsProvider = StreamProvider<List<Recording>>(
  (ref) => ref.watch(recordingRepositoryProvider).watchAll(),
);

/// Recordings that contain a text, newest first.
final searchProvider = StreamProvider.autoDispose
    .family<List<SearchMatch>, String>(
      (ref, text) => ref.watch(recordingRepositoryProvider).search(text),
    );

/// [line] is the first matching line, or null if only the title matches. [roman]
/// is the user's own spelling of it, if there is one.
typedef SearchMatch = ({Recording recording, String? line, String? roman});

final recordingProvider = StreamProvider.autoDispose.family<Recording?, int>(
  (ref, id) => ref.watch(recordingRepositoryProvider).watch(id),
);

final segmentsProvider = StreamProvider.autoDispose.family<List<Segment>, int>(
  (ref, id) => ref.watch(recordingRepositoryProvider).watchSegments(id),
);

/// Saved audio files and their transcripts.
class RecordingRepository {
  RecordingRepository(this._database, this._audioFolder);

  final AppDatabase _database;
  final Directory _audioFolder;

  File audioFile(Recording recording) =>
      File(p.join(_audioFolder.path, recording.audioFile));

  Stream<List<Recording>> watchAll() =>
      (_database.select(_database.recordings)
            ..where(
              (r) => r.status.equalsValue(RecordingStatus.recording).not(),
            )
            ..orderBy([
              (r) => OrderingTerm.desc(r.createdAt),
              (r) => OrderingTerm.desc(r.id),
            ]))
          .watch();

  Stream<List<SearchMatch>> search(String text) {
    // % and _ have a special meaning in LIKE.
    final escaped = text.replaceAllMapped(
      RegExp('[!%_]'),
      (match) => '!${match[0]}',
    );
    // Either script finds a line, whichever one is shown.
    return _database
        .customSelect(
          '''
          SELECT r.*, s.content AS line, s.roman AS line_roman
          FROM recordings r
          LEFT JOIN segments s ON s.id = (
            SELECT id FROM segments
            WHERE recording_id = r.id AND (
              content LIKE ?1 ESCAPE '!'
              OR COALESCE(roman, to_roman(content)) LIKE ?1 ESCAPE '!'
            )
            ORDER BY start_ms LIMIT 1
          )
          WHERE r.status <> ?2 AND (
            s.id IS NOT NULL
            OR r.title LIKE ?1 ESCAPE '!'
            OR to_roman(r.title) LIKE ?1 ESCAPE '!'
          )
          ORDER BY r.created_at DESC, r.id DESC
          ''',
          variables: [
            Variable('%$escaped%'),
            Variable(RecordingStatus.recording.name),
          ],
          readsFrom: {_database.recordings, _database.segments},
        )
        .watch()
        .map(
          (rows) => [
            for (final row in rows)
              (
                recording: _database.recordings.map(row.data),
                line: row.readNullable<String>('line'),
                roman: row.readNullable<String>('line_roman'),
              ),
          ],
        );
  }

  Stream<Recording?> watch(int id) => (_database.select(
    _database.recordings,
  )..where((r) => r.id.equals(id))).watchSingleOrNull();

  Future<Recording?> find(int id) => (_database.select(
    _database.recordings,
  )..where((r) => r.id.equals(id))).getSingleOrNull();

  Stream<List<Segment>> watchSegments(int id) =>
      (_database.select(_database.segments)
            ..where((s) => s.recordingId.equals(id))
            ..orderBy([(s) => OrderingTerm.asc(s.startMs)]))
          .watch();

  /// Adds a row for audio that is about to be written to [audioFile].
  Future<Recording> create({
    required String title,
    required String extension,
    required RecordingSource source,
    RecordingStatus status = RecordingStatus.recording,
  }) async {
    await _audioFolder.create(recursive: true);
    final now = DateTime.now();
    return _database
        .into(_database.recordings)
        .insertReturning(
          RecordingsCompanion.insert(
            title: title,
            audioFile: '${now.microsecondsSinceEpoch}$extension',
            source: source,
            status: status,
            createdAt: now,
          ),
        );
  }

  /// Copies [audio] into the app, so the original can be moved or deleted.
  Future<Recording> import(
    String title,
    String extension,
    RecordingSource source,
    Future<void> Function(File target) copy,
  ) async {
    final recording = await create(
      title: title,
      extension: extension,
      source: source,
    );
    try {
      await copy(audioFile(recording));
    } catch (_) {
      await delete(recording);
      rethrow;
    }
    await setStatus(recording.id, RecordingStatus.pending);
    return recording;
  }

  Future<void> _update(int id, RecordingsCompanion values) => (_database.update(
    _database.recordings,
  )..where((r) => r.id.equals(id))).write(values);

  Future<void> setStatus(int id, RecordingStatus status) =>
      _update(id, RecordingsCompanion(status: Value(status)));

  Future<void> setDuration(int id, Duration duration) => _update(
    id,
    RecordingsCompanion(durationMs: Value(duration.inMilliseconds)),
  );

  Future<void> rename(int id, String title) =>
      _update(id, RecordingsCompanion(title: Value(title)));

  /// Replaces the transcript of recording [id].
  Future<void> saveTranscript(
    int id,
    TranscriptionResult result, {
    required String model,
    required Duration timeTaken,
  }) => _database.transaction(() async {
    await _deleteSegments(id);
    await _database.batch(
      (batch) => batch.insertAll(_database.segments, [
        for (final segment in result.segments)
          SegmentsCompanion.insert(
            recordingId: id,
            startMs: segment.start.inMilliseconds,
            endMs: segment.end.inMilliseconds,
            content: segment.text,
          ),
      ]),
    );
    await _update(
      id,
      RecordingsCompanion(
        status: const Value(RecordingStatus.done),
        language: Value(result.language),
        model: Value(model),
        timeTakenMs: Value(timeTaken.inMilliseconds),
        edited: const Value(false),
      ),
    );
  });

  /// Saves the user's correction of one line. An empty line is kept, but not
  /// shown, so it can still be filled in again.
  ///
  /// [segment] is the stored line and [text] what the user typed in [script].
  /// Text in Roman letters cannot be turned back into Devanagari, so it is kept
  /// next to the original.
  Future<void> editSegment(
    Segment segment,
    String text, [
    HindiScript script = HindiScript.devanagari,
  ]) => _database.transaction(() async {
    final spelling =
        script == HindiScript.roman && hasDevanagari(segment.content);
    await (_database.update(
      _database.segments,
    )..where((s) => s.id.equals(segment.id))).write(
      spelling
          ? SegmentsCompanion(roman: Value(text))
          : SegmentsCompanion(content: Value(text), roman: const Value(null)),
    );
    await _update(
      segment.recordingId,
      const RecordingsCompanion(edited: Value(true)),
    );
  });

  Future<void> _deleteSegments(int id) => (_database.delete(
    _database.segments,
  )..where((s) => s.recordingId.equals(id))).go();

  /// Deletes the recording, its transcript and its audio file.
  Future<void> delete(Recording recording) async {
    await (_database.delete(
      _database.recordings,
    )..where((r) => r.id.equals(recording.id))).go();
    final file = audioFile(recording);
    if (await file.exists()) await file.delete();
  }

  /// Cleans up after the app was closed or crashed in the middle of something.
  /// Call once at startup.
  Future<void> recover() async {
    final unfinished =
        await (_database.select(_database.recordings)..where(
              (r) => r.status.isInValues([
                RecordingStatus.recording,
                RecordingStatus.running,
              ]),
            ))
            .get();
    for (final recording in unfinished) {
      // A half-copied import is useless; a half-made recording is not.
      if (recording.status == RecordingStatus.recording &&
          (recording.source != RecordingSource.microphone ||
              !await repairRecording(audioFile(recording)))) {
        await delete(recording);
        continue;
      }
      // An earlier transcript is still there if a repeat was interrupted.
      await setStatus(
        recording.id,
        recording.language == null
            ? RecordingStatus.pending
            : RecordingStatus.done,
      );
    }
  }
}
