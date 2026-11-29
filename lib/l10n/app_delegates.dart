import 'package:material_ui/material_ui.dart';

import 'app_localizations.dart';

/// Los delegados de idioma de la app. Los widgets son de `material_ui` (pla-10) y buscan SU
/// MaterialLocalizations: los de `AppLocalizations.localizationsDelegates` (flutter_localizations,
/// generados por gen-l10n) registran el de `package:flutter/material.dart` y en espanol cada TextField
/// fallaba con "No MaterialLocalizations found" (en ingles no se veia: material_ui trae el ingles por
/// defecto). `GlobalMaterialLocalizations.delegates` de material_ui incluye tambien los de Cupertino y
/// Widgets.
const List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates = [
  AppLocalizations.delegate,
  ...GlobalMaterialLocalizations.delegates,
];
