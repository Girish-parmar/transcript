import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:whisper_engine/whisper_engine.dart';

import '../../../data/models/speech_model.dart';
import '../../../data/text/roman.dart';

/// Set at startup.
final preferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('preferencesProvider must be overridden'),
);

class Settings {
  const Settings({
    required this.locale,
    required this.language,
    required this.model,
    required this.script,
    required this.setupDone,
  });

  /// Interface language, or null to follow the device.
  final Locale? locale;
  final LanguageChoice language;
  final SpeechModel model;

  /// The letters Hindi is shown and exported in.
  final HindiScript script;
  final bool setupDone;
}

final settingsProvider = NotifierProvider<SettingsController, Settings>(
  SettingsController.new,
);

class SettingsController extends Notifier<Settings> {
  static const _locale = 'locale';
  static const _language = 'language';
  static const _model = 'model';
  static const _script = 'script';
  static const _setupDone = 'setupDone';

  SharedPreferences get _preferences => ref.read(preferencesProvider);

  @override
  Settings build() {
    final locale = _preferences.getString(_locale);
    return Settings(
      locale: locale == null ? null : Locale(locale),
      language:
          LanguageChoice.values.asNameMap()[_preferences.getString(
            _language,
          )] ??
          LanguageChoice.auto,
      model:
          SpeechModel.values.asNameMap()[_preferences.getString(_model)] ??
          // The only model that is usable for Hindi (see docs/ENGINE_TEST.md).
          SpeechModel.accurate,
      script:
          HindiScript.values.asNameMap()[_preferences.getString(_script)] ??
          HindiScript.devanagari,
      setupDone: _preferences.getBool(_setupDone) ?? false,
    );
  }

  Future<void> setLocale(Locale? locale) async {
    if (locale == null) {
      await _preferences.remove(_locale);
    } else {
      await _preferences.setString(_locale, locale.languageCode);
    }
    ref.invalidateSelf();
  }

  Future<void> setLanguage(LanguageChoice language) async {
    await _preferences.setString(_language, language.name);
    ref.invalidateSelf();
  }

  Future<void> setModel(SpeechModel model) async {
    await _preferences.setString(_model, model.name);
    ref.invalidateSelf();
  }

  Future<void> setScript(HindiScript script) async {
    await _preferences.setString(_script, script.name);
    ref.invalidateSelf();
  }

  Future<void> finishSetup() async {
    await _preferences.setBool(_setupDone, true);
    ref.invalidateSelf();
  }
}
