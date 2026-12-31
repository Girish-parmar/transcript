import 'package:drift/drift.dart';
import 'package:sqlite3/common.dart';
import 'package:whisper_engine/whisper_engine.dart' show SpokenLanguage;

import '../text/roman.dart';

part 'database.g.dart';

enum RecordingSource { microphone, file, sample }

enum RecordingStatus {
  /// The microphone is still writing the file.
  recording,

  /// Saved, but not transcribed: never started, cancelled or interrupted.
  pending,
  running,
  done,
  failed,
}

/// One saved audio file and the state of its transcript.
@DataClassName('Recording')
class Recordings extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text()();

  /// File name inside the app's audio folder.
  TextColumn get audioFile => text()();
  TextColumn get source => textEnum<RecordingSource>()();
  TextColumn get status => textEnum<RecordingStatus>()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get durationMs => integer().nullable()();

  // Describe the transcript; null until there is one.
  TextColumn get language => textEnum<SpokenLanguage>().nullable()();
  TextColumn get model => text().nullable()();
  IntColumn get timeTakenMs => integer().nullable()();

  /// The user corrected the text by hand.
  BoolColumn get edited => boolean().withDefault(const Constant(false))();
}

/// A line of a transcript.
@TableIndex(name: 'segments_by_recording', columns: {#recordingId, #startMs})
class Segments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get recordingId =>
      integer().references(Recordings, #id, onDelete: KeyAction.cascade)();
  IntColumn get startMs => integer()();
  IntColumn get endMs => integer()();
  TextColumn get content => text()();

  /// The user's own Roman spelling of a line with Devanagari. If null, it is
  /// worked out from [content] when needed.
  TextColumn get roman => text().nullable()();
}

extension SegmentScript on Segment {
  /// This line as it is shown in [script].
  Segment inScript(HindiScript script) => script == HindiScript.roman
      ? copyWith(content: roman ?? toRoman(content))
      : this;
}

/// Lets database queries use [toRoman]. Pass it as the "setup" of a database.
void addTextFunctions(CommonDatabase database) => database.createFunction(
  functionName: 'to_roman',
  argumentCount: const AllowedArgumentCount(1),
  deterministic: true,
  function: (arguments) => toRoman(arguments.first! as String),
);

@DriftDatabase(tables: [Recordings, Segments])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (migrator, from, to) async {
      if (from < 2) await migrator.addColumn(recordings, recordings.edited);
      if (from < 3) await migrator.addColumn(segments, segments.roman);
    },
    beforeOpen: (_) => customStatement('PRAGMA foreign_keys = ON'),
  );
}
