import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../app/di/injection.dart';
import '../features/settings/domain/repositories/i_settings_repository.dart';
import 'app_localizations.dart';
import 'language_mode.dart';

/// Los textos de la app SIN un BuildContext (avisos, el aviso de la biometría, isolates de fondo).
///
/// Manda el idioma elegido en Ajustes; con "Sistema", o sin DI (isolate de fondo de Android), el del sistema si la
/// app lo tiene, y si no, inglés.
Future<AppLocalizations> loadAppL10n() async {
  var lang = ui.PlatformDispatcher.instance.locale.languageCode;
  try {
    if (getIt.isRegistered<ISettingsRepository>()) {
      final settings = await getIt<ISettingsRepository>().getSettings();
      final chosen = LanguageMode.fromKey(settings.locale).locale;
      if (chosen != null) lang = chosen.languageCode;
    }
  } catch (_) {
    // Sin ajustes legibles: el idioma del sistema.
  }
  final supported = AppLocalizations.supportedLocales.any(
    (l) => l.languageCode == lang,
  );
  return AppLocalizations.delegate.load(Locale(supported ? lang : 'en'));
}
