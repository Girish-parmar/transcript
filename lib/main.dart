import 'dart:io';

import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'data/database/database.dart';
import 'data/database/recording_repository.dart';
import 'data/models/model_controller.dart';
import 'data/models/model_store.dart';
import 'features/settings/logic/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await getApplicationSupportDirectory();
  final preferences = await SharedPreferences.getInstance();
  final recordings = RecordingRepository(
    AppDatabase(
      driftDatabase(
        name: 'transcripts',
        native: DriftNativeOptions(
          databaseDirectory: () async => storage,
          setup: addTextFunctions,
        ),
      ),
    ),
    Directory(p.join(storage.path, 'audio')),
  );
  await recordings.recover();
  runApp(
    ProviderScope(
      overrides: [
        modelStoreProvider.overrideWithValue(
          ModelStore(Directory(p.join(storage.path, 'models'))),
        ),
        recordingRepositoryProvider.overrideWithValue(recordings),
        preferencesProvider.overrideWithValue(preferences),
      ],
      child: const TranscriptApp(),
    ),
  );
}
