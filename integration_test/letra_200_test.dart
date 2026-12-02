import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:solokey/app/di/injection.dart';
import 'package:solokey/features/autofill/presentation/quick_fill_screen.dart';
import 'package:solokey/features/credentials/application/credentials_provider.dart';
import 'package:solokey/features/credentials/domain/entities/credential.dart';
import 'package:solokey/features/credentials/presentation/credential_detail_screen.dart';
import 'package:solokey/features/credentials/presentation/credential_form_screen.dart';
import 'package:solokey/features/credentials/presentation/password_history_screen.dart';
import 'package:solokey/features/credentials/presentation/vault/vault_list.dart';
import 'package:solokey/features/folders/application/folders_provider.dart';
import 'package:solokey/features/vault_transfer/presentation/backup_flow_screen.dart';
import 'package:solokey/features/vault_transfer/presentation/import_flow_screen.dart';
import 'package:solokey/features/secure_files/presentation/secure_files_screen.dart';
import 'package:solokey/features/settings/presentation/settings_screen.dart';
import 'package:solokey/features/sync/presentation/sync_screen.dart';
import 'package:solokey/features/vault_access/application/recovery_practice.dart';
import 'package:solokey/features/vault_access/application/vault_state_provider.dart';
import 'package:solokey/features/vault_access/presentation/recovery_practice_screen.dart';
import 'package:solokey/features/vault_access/presentation/recovery_screen.dart';
import 'package:solokey/features/vault_access/presentation/setup_screen.dart';
import 'package:solokey/features/vault_access/presentation/unlock_screen.dart';
import 'package:solokey/l10n/app_localizations.dart';
import 'package:solokey/router/app_router.dart';
import 'package:solokey/shared/widgets/kit/kit.dart';

import 'package:solokey/main.dart' as app;

import 'support/accesibilidad.dart';
import 'support/e2e_helpers.dart';

/// CAL-1: las pantallas de la v2 con la letra del sistema al 200 %, en claro y oscuro y en español e inglés,
/// con lo largo que pueden mostrar (errores, avisos, el codigo de recuperacion), sin desbordes.
///
/// Hoy cubre el acceso (PAN-1: primer uso en sus tres pasos, desbloqueo y recuperacion en sus dos pasos; PAN-14
/// practicar el codigo), la
/// boveda vacia y con datos largos (PAN-2) y el detalle de cada tipo (PAN-3). Cada PAN nueva suma aqui su
/// recorrido con [RevisionLetraYTemas.revisar] (o en su propia E2E con el mismo ayudante).
///
/// Borra la carpeta de datos AISLADA (NUC-6): solo corre con `E2E_ALLOW_WIPE=1` y `SOLOKEY_DATA_DIR`.
/// Zero-Print: no se registra ningun secreto.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Larga a proposito (dato largo en el campo) y cumple las reglas de la maestra.
  const maestra = 'Una-contrasena-maestra-larga#2026-para-letra-grande';

  testWidgets(
    'acceso al 200 % en claro y oscuro, es y en, sin desbordes',
    (tester) async {
      await resetVault();
      RevisionLetraYTemas.prepararAntesDeArrancar(tester);

      final delTest = FlutterError.onError;
      app.main(
        const <String>[],
      ); // sin await (en escritorio main espera a la ventana)
      final rev = RevisionLetraYTemas.instalar(delTest);

      // --- Primer uso, paso 1: maestra (con el error de confirmacion a la vista) ---
      await waitFor(tester, find.byType(SetupScreen));
      var l = AppLocalizations.of(tester.element(find.byType(SetupScreen)));
      await rev.revisar(tester, 'Primer uso, paso 1');

      await _escribir(tester, l.unlockMasterPasswordHint, maestra);
      await _escribir(tester, l.setupConfirmLabel, '${maestra}x');
      await _tocar(tester, l.setupCreateButton);
      await waitFor(tester, find.text(l.setupPasswordsMismatch));
      await rev.revisar(tester, 'Primer uso, paso 1 con error');
      // Cambiar de tema o de idioma (el sistema lo hace solo al anochecer) no borra lo escrito.
      _esperaTexto(tester, l.unlockMasterPasswordHint, maestra);
      _esperaTexto(tester, l.setupConfirmLabel, '${maestra}x');

      await _escribir(tester, l.setupConfirmLabel, maestra);
      _esperaTexto(tester, l.setupConfirmLabel, maestra);
      await _tocar(tester, l.setupCreateButton);

      // --- Paso 2: el codigo de recuperacion y el grupo mal escrito ---
      await waitFor(
        tester,
        find.text(l.setupStepSaveCode),
        timeout: const Duration(seconds: 60),
      ); // Argon2id en un emulador lento
      final codigo = tester
          .widget<SelectableText>(find.byType(SelectableText))
          .data!;
      final grupos = codigo.split('-');
      expect(find.text(l.singleCopyTitle), findsOneWidget);
      // PAN-16: el codigo entre dos lineas finas, sin caja, con copiar a la vista.
      expect(find.byType(SecretBlock), findsOneWidget);
      expect(find.byTooltip(l.recoveryCopyCode), findsOneWidget);
      await rev.revisar(tester, 'Primer uso, paso 2');

      final pedido = List.generate(grupos.length, (i) => i + 1).firstWhere(
        (n) => fieldByLabel(l.setupCodeConfirmLabel(n)).evaluate().isNotEmpty,
      );
      final campoGrupo = l.setupCodeConfirmLabel(pedido);
      await _escribirYEnviar(tester, campoGrupo, 'NOPE');
      await waitFor(tester, find.text(l.setupCodeConfirmWrong(pedido)));
      await rev.revisar(tester, 'Primer uso, paso 2 con error');
      await _escribirYEnviar(tester, campoGrupo, grupos[pedido - 1]);

      // --- Paso 3: importar (opcional) ---
      await waitFor(tester, find.text(l.setupStepImport));
      await rev.revisar(tester, 'Primer uso, paso 3');
      await _tocar(tester, l.setupImportDone);

      // --- La boveda vacia (PAN-2) ---
      await waitFor(tester, find.byType(VaultList).hitTestable());
      await rev.revisar(tester, 'Boveda vacia');

      // --- Desbloqueo, con la maestra mal escrita ---
      ProviderScope.containerOf(
        tester.element(find.byType(VaultList)),
      ).read(vaultNotifierProvider.notifier).lock();
      await waitFor(tester, find.byType(UnlockScreen));
      l = AppLocalizations.of(tester.element(find.byType(UnlockScreen)));
      await rev.revisar(tester, 'Desbloqueo');
      // PAN-13: el lector de pantalla dice el nombre, la biometria o Windows Hello si hay (y despues "o escribe tu
      // contrasena"), el campo, el boton y la salida si se olvido.
      final conBio = find
          .text(l.unlockOrUseMasterPassword)
          .evaluate()
          .isNotEmpty;
      await revisarOrdenDeLectura(tester, 'Desbloqueo', [
        'SoloKey',
        if (conBio) ...[
          Platform.isWindows
              ? l.unlockWithWindowsHello
              : l.unlockWithBiometrics,
          l.unlockOrUseMasterPassword,
        ],
        l.unlockMasterPasswordHint,
        l.unlockButton,
        l.unlockForgotPassword,
      ]);

      await _escribir(tester, l.unlockMasterPasswordHint, '${maestra}x');
      await _tocar(tester, l.unlockButton);
      await waitFor(
        tester,
        find.byType(Notice),
        timeout: const Duration(seconds: 60),
      );
      await rev.revisar(tester, 'Desbloqueo con error');

      // --- Recuperacion: codigo mal, codigo bien, paso 2 con la confirmacion distinta ---
      await _tocar(tester, l.unlockForgotPassword);
      await waitFor(tester, find.byType(RecoveryScreen));
      await rev.revisar(tester, 'Recuperacion, paso 1');

      await _escribir(tester, l.recoveryCodeTitle, 'AAAA-BBBB-CCCC');
      await _tocar(tester, l.recoveryVerifyButton);
      await waitForAny(tester, [
        find.text(l.recoveryWrongCode),
        find.text(l.recoveryEnterCode),
      ]);
      await rev.revisar(tester, 'Recuperacion, paso 1 con error');

      await _escribir(tester, l.recoveryCodeTitle, codigo);
      await _tocar(tester, l.recoveryVerifyButton);
      await waitFor(
        tester,
        find.text(l.recoveryCodeVerified),
        timeout: const Duration(seconds: 60),
      );
      await rev.revisar(tester, 'Recuperacion, paso 2');

      await _escribir(tester, l.recoveryNewPasswordLabel, maestra);
      await _escribir(tester, l.setupConfirmLabel, '${maestra}x');
      await _tocar(tester, l.recoveryResetButton);
      await waitFor(tester, find.text(l.setupPasswordsMismatch));
      await rev.revisar(tester, 'Recuperacion, paso 2 con error');

      // Sin cambiar la maestra: de vuelta al desbloqueo, y se entra con la de siempre. Toca practicar el codigo
      // (PAN-14): la fecha se adelanta en vez de esperar tres meses.
      GoRouter.of(tester.element(find.byType(RecoveryScreen))).pop();
      await waitFor(tester, find.byType(UnlockScreen));
      await getIt<FlutterSecureStorage>().write(
        key: RecoveryPractice.kDueAt,
        value: '0',
      );
      await _escribir(tester, l.unlockMasterPasswordHint, maestra);
      await _tocar(tester, l.unlockButton);

      // --- Practicar el codigo (PAN-14), con el codigo mal escrito ---
      await waitFor(
        tester,
        find.byType(RecoveryPracticeScreen),
        timeout: const Duration(seconds: 60),
      );
      await _esperarQueSeVaya(tester, find.byType(UnlockScreen));
      await rev.revisar(tester, 'Practicar el codigo');
      await _escribir(tester, l.recoveryCodeTitle, 'AAAA-BBBB-CCCC');
      await _tocar(tester, l.recoveryPracticeCheck);
      await waitFor(
        tester,
        find.text(l.recoveryPracticeNewCode),
        timeout: const Duration(seconds: 60),
      );
      await rev.revisar(tester, 'Practicar el codigo con error');
      await _tocar(tester, l.recoveryPracticeLater);
      await waitFor(
        tester,
        find.byType(VaultList).hitTestable(),
        timeout: const Duration(seconds: 60),
      );
      await _esperarQueSeVaya(tester, find.byType(UnlockScreen));

      // --- La boveda con datos largos (PAN-2) y el detalle de cada tipo (PAN-3) ---
      final titulos = await _sembrarDatosLargos(tester);
      await waitFor(tester, find.text(titulos.first));
      await rev.revisar(tester, 'Boveda con datos largos');

      for (final t in titulos) {
        await _tocarElemento(
          tester,
          find.descendant(of: find.byType(VaultList), matching: find.text(t)),
        );
        await waitFor(tester, find.byType(CredentialDetailScreen));
        await rev.revisar(tester, 'Detalle "${t.substring(0, 12)}..."');
        // En el celular el detalle es otra ruta; en el escritorio, el panel de la derecha.
        if (find.byType(VaultList).hitTestable().evaluate().isEmpty) {
          // El atras del sistema: el detalle de la v2 no usa BackButton.
          await tester.binding.handlePopRoute();
          await tester.pump(const Duration(milliseconds: 300));
        }
        await waitFor(tester, find.byType(VaultList).hitTestable());
      }

      // --- Ajustes (PAN-8) con el aviso de que SoloKey no sea la unica copia (PAN-11) ---
      await _irA(tester, l.navSettings);
      await waitFor(tester, find.byType(SettingsView));
      final aviso = find.descendant(
        of: find.byType(SettingsView),
        matching: find.text(l.singleCopyTitle),
      );
      await tester.scrollUntilVisible(
        aviso,
        200,
        scrollable: find
            .descendant(
              of: find.byType(SettingsView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await rev.revisar(tester, 'Ajustes con el aviso de unica copia');
      await _irA(tester, l.navVault);
      await waitFor(tester, find.byType(VaultList).hitTestable());

      // --- PAN-12: el resto de las pantallas de la v2 ---
      await _restoDePantallas(tester, rev, l);

      // --- El escritorio (PAN-9): la paleta, la hoja de atajos, la barra plegada y Quick-Fill ---
      if (find.byType(NavItem).evaluate().isNotEmpty) {
        final paleta = find.byType(CommandPanel);
        await _conCtrl(tester, LogicalKeyboardKey.keyK);
        await waitFor(tester, paleta);
        await tester.enterText(
          find.descendant(of: paleta, matching: find.byType(TextField)),
          'Banco',
        );
        await waitFor(
          tester,
          find.descendant(
            of: paleta,
            matching: find.text(l.shortcutCopyUsername),
          ),
        );
        await rev.revisar(tester, 'Paleta Ctrl+K con una credencial');
        await tester.binding.handlePopRoute();
        await _esperarQueSeVaya(tester, paleta);

        await _conCtrl(tester, LogicalKeyboardKey.slash);
        await waitFor(tester, find.text(l.shortcutsSheetTitle));
        await rev.revisar(tester, 'Hoja de atajos');
        await tester.binding.handlePopRoute();
        await _esperarQueSeVaya(tester, find.byType(PaperSheet));

        await tapVisible(tester, find.byTooltip(l.desktopSidebarFold));
        await waitFor(tester, find.byTooltip(l.desktopSidebarUnfold));
        await rev.revisar(tester, 'Barra plegada');
        await tapVisible(tester, find.byTooltip(l.desktopSidebarUnfold));
        await waitFor(tester, find.byTooltip(l.desktopSidebarFold));

        GoRouter.of(
          tester.element(find.byType(VaultList)),
        ).go(AppRoutes.quickFill);
        await waitFor(tester, find.byType(QuickFillScreen));
        await rev.revisar(tester, 'Quick-Fill');
      }
      rev.terminar();
    },
    // Solo con datos aislados y el permiso explicito de borrar.
    skip: !e2eCanWipe,
  );
}

/// PAN-12: carpetas, el formulario (con su error), Seguridad, y lo que se abre desde Ajustes (Sincronizacion,
/// crear respaldo, importar y archivos seguros), cada una al 200 %, claro y oscuro, es y en. Vuelve a la boveda.
Future<void> _restoDePantallas(
  WidgetTester tester,
  RevisionLetraYTemas rev,
  AppLocalizations l,
) async {
  final escritorio = find.byType(NavItem).evaluate().isNotEmpty;
  const carpeta = 'Cuentas del trabajo y de la familia extendida';

  // Carpetas: el arbol, la boveda dentro de una (con su ruta) y la hoja de administrarla.
  await tapVisible(tester, find.text(l.vaultFilterFolder));
  await waitFor(tester, find.text(carpeta));
  await rev.revisar(tester, 'Arbol de carpetas');
  await tapVisible(tester, find.text(carpeta).last);
  await waitFor(tester, find.text(l.vaultManageFolder));
  await rev.revisar(tester, 'Boveda dentro de una carpeta');
  await tapVisible(tester, find.text(l.vaultManageFolder));
  await waitFor(tester, find.byType(PaperSheet));
  await rev.revisar(tester, 'Administrar la carpeta');
  await tester.binding.handlePopRoute();
  await _esperarQueSeVaya(tester, find.byType(PaperSheet));
  await tapVisible(tester, find.widgetWithText(TextButton, l.navVault));
  await _esperarQueSeVaya(tester, find.text(l.vaultManageFolder));

  // El formulario de una nueva y "Crear" sin titulo: el error a la vista.
  if (escritorio) {
    await tapVisible(tester, find.byTooltip(l.desktopNewCredentialTooltip));
  } else {
    GoRouter.of(
      tester.element(find.byType(VaultList)),
    ).push(AppRoutes.credentialCreate);
  }
  await waitFor(tester, find.byType(CredentialFormScreen));
  await rev.revisar(tester, 'Formulario nuevo');
  await _cerrarTeclado(tester);
  await tapVisible(tester, find.text(l.formCreateCredential));
  await waitFor(tester, find.text(l.formFieldRequired));
  await rev.revisar(tester, 'Formulario con error');
  await tester.binding.handlePopRoute(); // vacio: se cierra sin preguntar
  await _esperarQueSeVaya(tester, find.byType(CredentialFormScreen));

  // Seguridad, con lo que el sembrado deja para revisar.
  await _irA(tester, l.navSecurity);
  await tester.pump(const Duration(milliseconds: 500));
  await rev.revisar(tester, 'Seguridad');
  await _irA(tester, l.navVault);
  await waitFor(tester, find.byType(VaultList).hitTestable());

  // Lo que se abre desde Ajustes (las mismas rutas que sus filas) y el historial de una contrasena (PAN-18).
  for (final (ruta, pantalla, nombre) in [
    (
      AppRoutes.passwordHistory.replaceAll(':id', 'l200-pass'),
      find.byType(PasswordHistoryScreen),
      'Historial de contrasenas',
    ),
    (AppRoutes.sync, find.byType(SyncScreen), 'Sincronizacion'),
    (AppRoutes.backup, find.byType(BackupFlowScreen), 'Crear respaldo'),
    (AppRoutes.importData, find.byType(ImportFlowScreen), 'Importar'),
    (AppRoutes.secureFiles, find.byType(SecureFilesScreen), 'Archivos seguros'),
  ]) {
    GoRouter.of(tester.element(find.byType(VaultList))).push(ruta);
    await waitFor(tester, pantalla);
    await tester.pump(const Duration(milliseconds: 500));
    await rev.revisar(tester, nombre);
    await tester.binding.handlePopRoute();
    await _esperarQueSeVaya(tester, pantalla);
    await waitFor(tester, find.byType(VaultList).hitTestable());
  }
}

/// Va a una seccion por la barra de abajo (celular) o la lateral (escritorio).
Future<void> _irA(WidgetTester tester, String seccion) async {
  final abajo = find.descendant(
    of: find.byType(PaperBottomBar),
    matching: find.text(seccion),
  );
  await tapVisible(
    tester,
    abajo.evaluate().isNotEmpty
        ? abajo
        : find.descendant(
            of: find.byType(NavItem),
            matching: find.text(seccion),
          ),
  );
  await tester.pump(const Duration(milliseconds: 300));
}

/// Guarda (cifrado, por los notifiers de la app) un registro de cada tipo con todo lo largo que puede traer:
/// titulo, usuario, sitio, notas, campos propios, carpeta y la llave publica. Devuelve los titulos.
Future<List<String>> _sembrarDatosLargos(WidgetTester tester) async {
  final c = ProviderScope.containerOf(tester.element(find.byType(VaultList)));
  final creds = c.read(credentialsNotifierProvider.notifier);
  final ahora = DateTime.now();
  final carpeta = await c
      .read(foldersNotifierProvider.notifier)
      .createFolder(name: 'Cuentas del trabajo y de la familia extendida');
  const largo =
      'Texto largo de prueba con palabras normales para ver como se parte en varias lineas';
  final registros = [
    Credential(
      id: 'l200-pass',
      type: CredentialType.password,
      title: 'Banco Nacional de Credito Hipotecario y Ahorro Popular',
      username: 'nombre.apellido.segundo-apellido@correo-muy-largo.example.com',
      password:
          'abc', // debil a proposito: trae el aviso "para revisar" y su pastilla
      website:
          'https://banca-en-linea.banco-nacional-de-credito.example.com/acceso/clientes',
      notes: largo,
      customFields: const [
        CustomField(
          label: 'Numero de cliente del banco',
          value: '0012345678901234',
        ),
      ],
      isFavorite: true,
      createdAt: ahora,
      updatedAt: ahora,
    ),
    Credential(
      id: 'l200-totp',
      type: CredentialType.totp,
      title: 'Cuenta de desarrollo con verificacion en dos pasos',
      username: 'usuario-con-nombre-largo-de-desarrollo',
      password: 'JBSWY3DPEHPK3PXP', // semilla publica del RFC
      createdAt: ahora,
      updatedAt: ahora,
    ),
    Credential(
      id: 'l200-ssh',
      type: CredentialType.sshKey,
      title: 'Servidor de produccion de la base de datos principal',
      sshKeyMetadata: const SshKeyMetadata(
        privateKey: 'l200-private-key',
        publicKey:
            'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIL200l200l200l200l200l200l200l200l200l200 '
            'equipo-de-operaciones@servidor-de-produccion.example.com',
      ),
      createdAt: ahora,
      updatedAt: ahora,
    ),
    Credential(
      id: 'l200-nota',
      type: CredentialType.secureNote,
      title: 'Instrucciones para la familia en caso de emergencia medica',
      notes: '$largo. $largo. $largo.',
      createdAt: ahora,
      updatedAt: ahora,
    ),
  ];
  for (final r in registros) {
    await creds.save(r);
  }
  await creds.moveToFolder('l200-pass', carpeta.id);
  return [for (final r in registros) r.title];
}

/// Cierra el teclado y los avisos de abajo (en el celular tapan) y toca el primero que encuentre.
Future<void> _tocarElemento(WidgetTester tester, Finder f) async {
  await _cerrarTeclado(tester);
  for (final m in tester.stateList<ScaffoldMessengerState>(
    find.byType(ScaffoldMessenger),
  )) {
    m.clearSnackBars();
  }
  await tester.pump(const Duration(milliseconds: 300));
  var desplazo = 'sin desplazar';
  // La lista es perezosa: al 200 % en el celular lo de abajo no esta construido hasta que se desplaza.
  if (f.evaluate().isEmpty) {
    // La lista de registros es el ultimo Scrollable vertical (ListView, o ReorderableListView con el
    // orden a mano); antes van la cabecera que se desliza si no cabe y la fila horizontal de filtros.
    final lista = find
        .descendant(
          of: find.byType(VaultList),
          matching: find.byWidgetPredicate(
            (w) =>
                w is Scrollable &&
                axisDirectionToAxis(w.axisDirection) == Axis.vertical,
          ),
        )
        .last;
    // Sin gestos: se mueve la posicion de arriba hacia abajo hasta que la fila se construya.
    final pos = tester.state<ScrollableState>(lista).position;
    pos.jumpTo(pos.minScrollExtent);
    await tester.pump();
    while (f.evaluate().isEmpty && pos.pixels < pos.maxScrollExtent) {
      pos.jumpTo(
        (pos.pixels + pos.viewportDimension / 2).clamp(
          pos.minScrollExtent,
          pos.maxScrollExtent,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    desplazo = 'desplazada a ${pos.pixels} de ${pos.maxScrollExtent}';
  }
  if (f.evaluate().isEmpty) {
    // Datos de prueba (no secretos): que el rojo diga que se buscaba y que habia en la lista.
    final hay = [
      for (final e
          in find
              .descendant(
                of: find.byType(VaultList),
                matching: find.byType(Text),
              )
              .evaluate())
        (e.widget as Text).data ?? '',
    ].where((t) => t.isNotEmpty).join(' | ');
    fail(
      'No aparece en la lista ($desplazo): $f. VaultList: '
      '${find.byType(VaultList).evaluate().length}. Textos: $hay',
    );
  }
  await tapVisible(tester, f.first);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Espera a que [f] ya no este en el arbol (la ruta de desbloqueo se va despues de mostrar la boveda).
Future<void> _esperarQueSeVaya(WidgetTester tester, Finder f) async {
  final fin = DateTime.now().add(const Duration(seconds: 10));
  while (DateTime.now().isBefore(fin)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (f.evaluate().isEmpty) return;
  }
  fail('Sigue en pantalla tras 10 s: $f');
}

/// Toca el campo y escribe, como una persona. `enterText` solo pide el teclado si el probador cree que el
/// campo no tiene el foco: si otro paso se lo quito (`unfocus` antes de tocar un boton), lo escrito no llega
/// a ningun campo. Tocarlo antes lo enfoca de verdad.
Future<void> _escribir(WidgetTester tester, String label, String texto) async {
  final campo = fieldByLabel(label);
  await tester.ensureVisible(campo);
  await tester.tap(campo);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.enterText(campo, texto);
  await tester.pump();
  _esperaTexto(tester, label, texto);
}

/// Falla si el campo [label] no tiene [texto] (sin imprimir lo que tiene: es una maestra).
void _esperaTexto(WidgetTester tester, String label, String texto) {
  final actual = tester.widget<TextField>(fieldByLabel(label)).controller?.text;
  expect(
    actual == texto,
    isTrue,
    reason:
        'el campo "$label" no tiene lo escrito (largo ${actual?.length}, se esperaba ${texto.length})',
  );
}

/// Escribe en el campo y pulsa "Listo" del teclado con el foco puesto, como una persona (en Android el IME
/// real devuelve su texto viejo si el campo pierde el foco antes).
Future<void> _escribirYEnviar(
  WidgetTester tester,
  String label,
  String texto,
) async {
  await _escribir(tester, label, texto);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pump(const Duration(milliseconds: 200));
}

/// Una tecla con Ctrl, como la pulsa una persona.
Future<void> _conCtrl(WidgetTester tester, LogicalKeyboardKey tecla) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(tecla);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pump(const Duration(milliseconds: 300));
}

/// Cierra el teclado (en Android tapa el boton) y toca el boton con ese texto.
Future<void> _tocar(WidgetTester tester, String texto) async {
  await _cerrarTeclado(tester);
  await tapVisible(tester, find.text(texto).last);
}

/// Quita el foco y espera a que el teclado real de Android termine de bajar: mientras baja, la pantalla se
/// mueve y un toque calculado antes cae en otro widget. En el escritorio no hay teclado y sale enseguida.
Future<void> _cerrarTeclado(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  final fin = DateTime.now().add(const Duration(seconds: 3));
  do {
    await tester.pump(const Duration(milliseconds: 100));
  } while (tester.view.viewInsets.bottom > 0 && DateTime.now().isBefore(fin));
  await tester.pump(const Duration(milliseconds: 300));
}
