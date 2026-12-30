import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'data/models/model_controller.dart';
import 'data/models/model_store.dart';
import 'features/settings/logic/settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await getApplicationSupportDirectory();
  final preferences = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [
        modelStoreProvider.overrideWithValue(
          ModelStore(Directory(p.join(storage.path, 'models'))),
        ),
        preferencesProvider.overrideWithValue(preferences),
      ],
      child: const TranscriptApp(),
    ),
  );
}
