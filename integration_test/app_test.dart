// Opens the real app on a device, downloads the smallest speech model and
// transcribes the bundled English sample.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transcript/data/models/model_store.dart';
import 'package:transcript/data/models/speech_model.dart';
import 'package:transcript/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('downloads a model and transcribes speech', (tester) async {
    final storage = await getApplicationSupportDirectory();
    final store = ModelStore(Directory(p.join(storage.path, 'models')));
    if (!store.isReady(SpeechModel.fast)) {
      await store.download(SpeechModel.fast);
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('setupDone', true);
    await preferences.setString('locale', 'en');
    await preferences.setString('model', SpeechModel.fast.name);

    await app.main();
    await tester.pumpAndSettle();
    await tester.tap(find.text('English sample'));

    final result = find.textContaining('water');
    final deadline = DateTime.now().add(const Duration(minutes: 8));
    while (result.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(result, findsWidgets);
  }, timeout: const Timeout(Duration(minutes: 15)));
}
