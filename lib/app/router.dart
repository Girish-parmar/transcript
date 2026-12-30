import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/library/ui/home_screen.dart';
import '../features/onboarding/ui/setup_screen.dart';
import '../features/recorder/ui/record_screen.dart';
import '../features/settings/logic/settings.dart';
import '../features/settings/ui/settings_screen.dart';
import '../features/transcript/ui/transcript_screen.dart';
import '../features/transcription/ui/progress_screen.dart';

abstract final class Routes {
  static const home = '/';
  static const setup = '/setup';
  static const record = '/record';
  static const progress = '/progress';
  static const settings = '/settings';
  static String transcript(int index) => '/transcript/$index';
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: ref.read(settingsProvider).setupDone
        ? Routes.home
        : Routes.setup,
    routes: [
      GoRoute(path: Routes.home, builder: (_, _) => const HomeScreen()),
      GoRoute(path: Routes.setup, builder: (_, _) => const SetupScreen()),
      GoRoute(path: Routes.record, builder: (_, _) => const RecordScreen()),
      GoRoute(path: Routes.progress, builder: (_, _) => const ProgressScreen()),
      GoRoute(path: Routes.settings, builder: (_, _) => const SettingsScreen()),
      GoRoute(
        path: '/transcript/:index',
        builder: (_, state) =>
            TranscriptScreen(index: int.parse(state.pathParameters['index']!)),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
