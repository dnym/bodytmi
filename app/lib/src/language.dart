import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'l10n/strings.dart';

/// The app's language: the phone's (default), or a fixed one.
enum AppLanguage {
  phone(null),
  english(Locale('en')),
  swedish(Locale('sv'));

  const AppLanguage(this.locale);

  /// `null` follows the phone's languages.
  final Locale? locale;
}

/// The chosen language. One per phone, kept beside the profile as
/// `<profile>.language.json` (read before unlocking, since the lock screen
/// is translated too).
final appLanguage = ValueNotifier(AppLanguage.phone);

final class LanguageSettings {
  static File _file(String profilePath) => File('$profilePath.language.json');

  /// Sets [appLanguage] from the saved choice; the phone's when none.
  static void load(String profilePath) {
    try {
      final j = jsonDecode(_file(profilePath).readAsStringSync());
      appLanguage.value = AppLanguage.values.firstWhere(
        (l) => j is Map && l.name == j['language'],
        orElse: () => AppLanguage.phone,
      );
    } on Object {
      appLanguage.value = AppLanguage.phone;
    }
  }

  static void save(String profilePath, AppLanguage language) {
    final file = _file(profilePath);
    final temp = File('${file.path}.tmp');
    temp.writeAsStringSync(
      jsonEncode({'schemaVersion': 1, 'language': language.name}),
      flush: true,
    );
    temp.renameSync(file.path);
    appLanguage.value = language;
  }
}

/// A [MaterialApp] in the chosen language, rebuilt when it changes.
Widget localizedApp(Widget Function(Locale? locale) build) =>
    ValueListenableBuilder(
      valueListenable: appLanguage,
      builder: (context, language, _) => build(language.locale),
    );

/// Language parameters every [MaterialApp] of the app takes.
const appSupportedLocales = S.supportedLocales;
const appLocalizationsDelegates = S.delegates;

/// The strings for the chosen language, or the phone's, for text shown
/// outside any screen (notifications, the system unlock prompt).
S currentStrings() {
  final locale =
      appLanguage.value.locale ??
      WidgetsBinding.instance.platformDispatcher.locale;
  return locale.languageCode == 'sv' ? const StringsSv() : const StringsEn();
}
