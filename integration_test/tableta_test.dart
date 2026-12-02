import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/core/presentation/layouts/desktop_main_layout.dart';
import 'package:solokey/features/credentials/application/credentials_provider.dart';
import 'package:solokey/features/credentials/domain/entities/credential.dart';
import 'package:solokey/features/credentials/presentation/credential_detail_screen.dart';
import 'package:solokey/features/credentials/presentation/credential_form_screen.dart';
import 'package:solokey/features/credentials/presentation/home_screen.dart';
import 'package:solokey/features/credentials/presentation/vault/vault_list.dart';
import 'package:solokey/features/vault_access/presentation/setup_screen.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'package:solokey/shared/widgets/kit/kit.dart';

import 'package:solokey/main.dart' as app;

import 'support/e2e_helpers.dart';

/// PAN-15: tableta y plegable. Con más de 720 de ancho Android usa el diseño de escritorio
/// (`ResponsiveLayout.isDesktop`): barra lateral, lista y detalle lado a lado. En el mismo emulador de las E2E
/// se pone el tamaño de pantalla de una tableta (1280 × 800 y girada) y de un plegable (cerrado, 701 de
/// ancho, y abierto, 841), con la letra al 200 %, en claro y oscuro y en español e inglés: el primer uso, la
/// bóveda, el detalle, el formulario, Seguridad, Sincronización y Ajustes, y el paso de un diseño al otro al
/// abrir o cerrar el plegable sin perder dónde se estaba.
///
/// Solo en Android (en Windows el diseño de escritorio ya lo recorren las otras E2E). Borra la carpeta de
/// datos AISLADA (NUC-6): solo corre con `E2E_ALLOW_WIPE=1` y `SOLOKEY_DATA_DIR`. Zero-Print.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const maestra = 'Una-contrasena-maestra-larga#2026-para-tableta';

  testWidgets(
    'tableta y plegable: diseño de escritorio en Android sin desbordes',
    (tester) async {
      await resetVault();
      RevisionLetraYTemas.prepararAntesDeArrancar(tester);
      _pantalla(tester, const Size(1280, 800)); // tableta apaisada
      addTearDown(tester.view.reset);

      final delTest = FlutterError.onError;
      app.main(const <String>[]); // sin await
      final rev = RevisionLetraYTemas.instalar(delTest);

      // --- Primer uso en la tableta ---
      await waitFor(tester, find.byType(SetupScreen));
      final l = AppLocalizations.of(tester.element(find.byType(SetupScreen)));
      await rev.revisar(tester, 'Tableta: primer uso');
      await _escribir(tester, l.unlockMasterPasswordHint, maestra);
      await _escribir(tester, l.setupConfirmLabel, maestra);
      await _tocar(tester, l.setupCreateButton);
      await waitFor(
        tester,
        find.text(l.setupStepSaveCode),
        timeout: const Duration(seconds: 60),
      );
      await rev.revisar(tester, 'Tableta: el código de recuperación');
      final codigo = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      final grupos = codigo.split('-');
      final pedido = List.generate(grupos.length, (i) => i + 1).firstWhere(
        (n) => fieldByLabel(l.setupCodeConfirmLabel(n)).evaluate().isNotEmpty,
      );
      await _escribir(tester, l.setupCodeConfirmLabel(pedido), grupos[pedido - 1]);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await waitFor(tester, find.text(l.setupStepImport));
      await _tocar(tester, l.setupImportDone);

      // --- La bóveda: diseño de escritorio (barra lateral), lista y detalle lado a lado ---
      await waitFor(tester, find.byType(VaultList).hitTestable());
      expect(find.byType(DesktopMainLayout), findsOneWidget,
          reason: 'con 1280 de ancho Android usa el diseño de escritorio');
      expect(find.byType(PaperBottomBar), findsNothing);
      final titulos = await _sembrar(tester);
      await waitFor(tester, find.text(titulos.first));
      await rev.revisar(tester, 'Tableta: bóveda');

      await tapVisible(
        tester,
        find.descendant(
          of: find.byType(VaultList),
          matching: find.text(titulos.first),
        ),
      );
      await waitFor(tester, find.byType(CredentialDetailScreen));
      expect(find.byType(VaultList).hitTestable(), findsOneWidget,
          reason: 'la lista sigue a la vista junto al detalle');
      await rev.revisar(tester, 'Tableta: detalle junto a la lista');

      // --- Girada: 800 de ancho, sigue el diseño de escritorio con el detalle a la vista ---
      _pantalla(tester, const Size(800, 1280));
      await waitFor(tester, find.byType(CredentialDetailScreen));
      expect(find.byType(DesktopMainLayout), findsOneWidget);
      await rev.revisar(tester, 'Tableta girada: detalle');

      // --- El formulario de una nueva, en el panel de la derecha ---
      _pantalla(tester, const Size(1280, 800));
      await waitFor(tester, find.byType(VaultList).hitTestable());
      FocusManager.instance.primaryFocus?.unfocus();
      await tapVisible(tester, find.byTooltip(l.desktopNewCredentialTooltip));
      await waitFor(tester, find.byType(CredentialFormScreen));
      await rev.revisar(tester, 'Tableta: formulario nuevo');
      // Atrás del sistema con el formulario en el panel: lo cierra (vacío, sin preguntar) y la app sigue.
      await tester.binding.handlePopRoute();
      final fin = DateTime.now().add(const Duration(seconds: 10));
      while (find.byType(CredentialFormScreen).evaluate().isNotEmpty &&
          DateTime.now().isBefore(fin)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(CredentialFormScreen), findsNothing,
          reason: 'atrás cierra el panel del formulario');
      expect(find.byType(VaultList).hitTestable(), findsOneWidget);

      // --- Seguridad, Sincronización y Ajustes desde la barra lateral ---
      for (final (seccion, nombre) in [
        (l.navSecurity, 'Seguridad'),
        (l.navSync, 'Sincronización'),
        (l.navSettings, 'Ajustes'),
      ]) {
        await tapVisible(
          tester,
          find.descendant(of: find.byType(NavItem), matching: find.text(seccion)),
        );
        await tester.pump(const Duration(milliseconds: 500));
        await rev.revisar(tester, 'Tableta: $nombre');
      }
      await tapVisible(
        tester,
        find.descendant(of: find.byType(NavItem), matching: find.text(l.navVault)),
      );
      await waitFor(tester, find.byType(VaultList).hitTestable());

      // --- Plegable cerrado (701): el diseño del celular con su barra de abajo ---
      _pantalla(tester, const Size(701, 841));
      await waitFor(tester, find.byType(PaperBottomBar));
      expect(find.byType(MobileHomeScreen), findsOneWidget);
      await waitFor(tester, find.byType(VaultList).hitTestable());
      await rev.revisar(tester, 'Plegable cerrado: bóveda');

      // --- Plegable abierto (841 × 701): de vuelta al escritorio, con la sesión abierta ---
      _pantalla(tester, const Size(841, 701));
      await waitFor(tester, find.byType(DesktopMainLayout));
      await waitFor(tester, find.byType(VaultList).hitTestable());
      expect(find.text(titulos.first), findsWidgets,
          reason: 'abrir el plegable no pierde la bóveda ni la sesión');
      await rev.revisar(tester, 'Plegable abierto: bóveda');
      rev.terminar();
    },
    // Solo Android, con datos aislados y el permiso explícito de borrar.
    skip: !e2eCanWipe || !Platform.isAndroid,
  );
}

/// El tamaño lógico de la pantalla (lo que la app ve en `MediaQuery`), con la densidad de una tableta.
void _pantalla(WidgetTester tester, Size logico) {
  const dpr = 2.0;
  tester.view.devicePixelRatio = dpr;
  tester.view.physicalSize = logico * dpr;
}

Future<List<String>> _sembrar(WidgetTester tester) async {
  final c = ProviderScope.containerOf(tester.element(find.byType(VaultList)));
  final creds = c.read(credentialsNotifierProvider.notifier);
  final ahora = DateTime.now();
  final registros = [
    Credential(
      id: 'tab-pass',
      type: CredentialType.password,
      title: 'Banco Nacional de Credito Hipotecario y Ahorro Popular',
      username: 'nombre.apellido.segundo-apellido@correo-muy-largo.example.com',
      password: 'abc', // débil a propósito: trae el aviso "para revisar"
      website: 'https://banca-en-linea.banco-nacional-de-credito.example.com',
      notes: 'Texto largo de prueba con palabras normales para ver como se parte',
      createdAt: ahora,
      updatedAt: ahora,
    ),
    Credential(
      id: 'tab-totp',
      type: CredentialType.totp,
      title: 'Cuenta de desarrollo con verificacion en dos pasos',
      password: 'JBSWY3DPEHPK3PXP', // semilla pública del RFC
      createdAt: ahora,
      updatedAt: ahora,
    ),
  ];
  for (final r in registros) {
    await creds.save(r);
  }
  return [for (final r in registros) r.title];
}

Future<void> _escribir(WidgetTester tester, String label, String texto) async {
  final campo = fieldByLabel(label);
  await tester.ensureVisible(campo);
  await tester.tap(campo);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.enterText(campo, texto);
  await tester.pump();
}

Future<void> _tocar(WidgetTester tester, String texto) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final fin = DateTime.now().add(const Duration(seconds: 3));
  do {
    await tester.pump(const Duration(milliseconds: 100));
  } while (tester.view.viewInsets.bottom > 0 && DateTime.now().isBefore(fin));
  await tester.pump(const Duration(milliseconds: 300));
  await tapVisible(tester, find.text(texto).last);
}
