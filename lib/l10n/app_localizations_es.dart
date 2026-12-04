// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get authDefaultReason => 'Verifica tu identidad para continuar';

  @override
  String get authCancelled => 'No se verificó tu identidad';

  @override
  String get vaultFilterTotp => 'Autenticadores';

  @override
  String get vaultFilterPasskeys => 'Passkeys';

  @override
  String get vaultFilterSsh => 'Llaves SSH';

  @override
  String get vaultFilterApiKeys => 'Claves de API';

  @override
  String get vaultFilterNotes => 'Notas';

  @override
  String get vaultFilterHidden => 'Ocultas';

  @override
  String get vaultFilterFolder => 'Carpeta';

  @override
  String get vaultFiltersLabel => 'Filtros de la bóveda';

  @override
  String vaultSortPill(String order) {
    return 'Orden: $order';
  }

  @override
  String get vaultSortManualShort => 'a mano';

  @override
  String get vaultSortTitleShort => 'A-Z';

  @override
  String get vaultSortRecentShort => 'recientes';

  @override
  String get vaultSortSheetTitle => 'Ordenar la bóveda';

  @override
  String vaultReviewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count por revisar',
      one: '1 por revisar',
    );
    return '$_temp0';
  }

  @override
  String get vaultReviewOpen => 'Abrir Seguridad';

  @override
  String get vaultPathLabel => 'Ruta de la carpeta';

  @override
  String get vaultManageFolder => 'Administrar carpeta';

  @override
  String get vaultCopyUser => 'Copiar usuario';

  @override
  String get vaultCopyPassword => 'Copiar contraseña';

  @override
  String get vaultCopyApiKey => 'Copiar clave de API';

  @override
  String get vaultCopyPublicKey => 'Copiar llave pública';

  @override
  String get vaultCopyAuthReason => 'Verifica tu identidad para copiar';

  @override
  String get vaultEmptyHint =>
      'Guarda contraseñas, códigos y llaves; todo queda cifrado en este equipo.';

  @override
  String get vaultEmptyAdd => 'Agregar la primera';

  @override
  String get vaultNoResultsHint =>
      'Prueba con otra búsqueda o quita los filtros.';

  @override
  String get vaultClearFilters => 'Quitar filtros';

  @override
  String get vaultFolderEmpty => 'No hay nada en esta carpeta';

  @override
  String get commonCancel => 'Cancelar';

  @override
  String get commonSave => 'Guardar';

  @override
  String get commonClose => 'Cerrar';

  @override
  String get commonDelete => 'Eliminar';

  @override
  String get commonRetry => 'Reintentar';

  @override
  String get commonClear => 'Limpiar';

  @override
  String get commonExpand => 'Expandir';

  @override
  String get commonCollapse => 'Contraer';

  @override
  String get commonShowPassword => 'Mostrar contraseña';

  @override
  String get commonHidePassword => 'Ocultar contraseña';

  @override
  String get formDeleteField => 'Eliminar campo';

  @override
  String get unlockSubtitle => 'Tu bóveda está cerrada';

  @override
  String get unlockMasterPasswordHint => 'Contraseña maestra';

  @override
  String get unlockButton => 'Desbloquear';

  @override
  String unlockLockedFor(String time) {
    return 'Bloqueado ($time)';
  }

  @override
  String get unlockWifiAvailable => 'Aprobar desde el celular';

  @override
  String get unlockForgotPassword => '¿Olvidaste tu contraseña maestra?';

  @override
  String get unlockFromMobile => 'Desbloqueando desde dispositivo móvil…';

  @override
  String unlockTooManyAttempts(String time) {
    return 'Demasiados intentos. Reintenta en $time.';
  }

  @override
  String get unlockLockoutRestarts =>
      'Si cierras SoloKey, la espera vuelve a empezar.';

  @override
  String unlockRemoteFailed(String msg) {
    return 'Desbloqueo remoto fallido: $msg';
  }

  @override
  String get unlockRemoteError => 'Error en desbloqueo remoto';

  @override
  String get unlockBiometricReason => 'Desbloquea tu bóveda';

  @override
  String get unlockWrongPassword => 'Contraseña maestra incorrecta';

  @override
  String unlockWrongPasswordLocked(String time) {
    return 'Contraseña incorrecta. Bloqueado $time.';
  }

  @override
  String get unlockVaultWiped =>
      'Bóveda borrada por demasiados intentos fallidos.';

  @override
  String get unlockBiometricFailed =>
      'Autenticación biométrica fallida o no configurada.';

  @override
  String get unlockGenericError => 'No se pudo desbloquear la bóveda.';

  @override
  String get unlockMigrating => 'Actualizando tu bóveda';

  @override
  String get unlockMigrationFailed =>
      'No se pudo actualizar; tu bóveda anterior sigue intacta.';

  @override
  String get recoveryUpdateTitle => 'Tu bóveda se actualizó';

  @override
  String get recoveryUpdateBody =>
      'Tu código de recuperación viejo ya no sirve. Guarda este nuevo: es la única forma de entrar si olvidas tu contraseña maestra.';

  @override
  String get recoveryPracticeTitle =>
      '¿Sigues teniendo tu código de recuperación?';

  @override
  String get recoveryPracticeBody =>
      'Cada tres meses te pedimos escribirlo, sin mostrártelo, para comprobar que lo tienes a mano. Es la única forma de entrar si olvidas tu contraseña maestra.';

  @override
  String get recoveryPracticeCheck => 'Comprobar';

  @override
  String get recoveryPracticeLater => 'Ahora no';

  @override
  String get recoveryPracticeWrong => 'No coincide';

  @override
  String get recoveryPracticeWrongBody =>
      'Revisa dónde lo guardaste e inténtalo de nuevo. Si ya no lo tienes, genera uno nuevo: el anterior dejará de servir.';

  @override
  String get recoveryPracticeNewCode => 'Generar uno nuevo';

  @override
  String get recoveryPracticeNewTitle => 'Tu código nuevo';

  @override
  String get recoveryPracticeNewBody =>
      'El anterior ya no sirve. Guarda este: es la única forma de entrar si olvidas tu contraseña maestra.';

  @override
  String get recoveryPracticeOk =>
      'Tu código sirve. Te lo volveremos a pedir en tres meses.';

  @override
  String get unlockWithWindowsHello => 'Desbloquear con Windows Hello';

  @override
  String get unlockWithBiometrics => 'Desbloquear con biometría';

  @override
  String get unlockOrUseMasterPassword => 'o escribe tu contraseña maestra';

  @override
  String unlockAttemptsBeforeLockout(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Quedan $count intentos antes del bloqueo temporal',
      one: 'Queda 1 intento antes del bloqueo temporal',
    );
    return '$_temp0';
  }

  @override
  String unlockAttemptsBeforeWipe(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Quedan $count intentos antes de borrar la bóveda',
      one: 'Queda 1 intento antes de borrar la bóveda',
    );
    return '$_temp0';
  }

  @override
  String get settingsSectionAppearance => 'Apariencia';

  @override
  String get settingsSectionLanguage => 'Idioma';

  @override
  String get settingsSectionQuickFill => 'Autocompletado rápido';

  @override
  String get settingsAutoLockLabel => 'Bloqueo automático';

  @override
  String settingsAutoLockValue(int minutes) {
    return '$minutes min';
  }

  @override
  String get settingsClearClipboardLabel => 'Limpiar lo copiado';

  @override
  String settingsClearClipboardValue(int seconds) {
    return '$seconds s';
  }

  @override
  String get settingsBiometricLabel => 'Desbloquear con huella o rostro';

  @override
  String get settingsBiometricSubtitle =>
      'La contraseña maestra sigue sirviendo';

  @override
  String get settingsBiometricUnavailable =>
      'No se activó: este celular no tiene huella ni bloqueo de pantalla. Configúralos en los ajustes del sistema y vuelve a intentarlo.';

  @override
  String get settingsHelloUnavailable =>
      'No se activó: Windows Hello no está configurado. Configúralo en la Configuración de Windows y vuelve a intentarlo.';

  @override
  String get settingsBiometricFailed => 'No se activó. Vuelve a intentarlo.';

  @override
  String get settingsObscureLabel => 'Ocultar al cambiar de app';

  @override
  String get settingsObscureSubtitle =>
      'Las apps recientes y las capturas no muestran tus datos';

  @override
  String get settingsAutostartLabel => 'Iniciar con Windows';

  @override
  String get settingsAutostartSubtitle => 'Arranca minimizado en la bandeja';

  @override
  String get settingsQuickFillDescription =>
      'Con el atajo, desde cualquier app: busca y copia usuario o contraseña';

  @override
  String get commonDisabled => 'Desactivado';

  @override
  String get settingsSectionAbout => 'Acerca de';

  @override
  String get settingsSectionDanger => 'Zona peligrosa';

  @override
  String get settingsThemeTitle => 'Tema';

  @override
  String get settingsDensityTitle => 'Densidad';

  @override
  String get densityComfortable => 'Cómoda';

  @override
  String get densityCompact => 'Compacta';

  @override
  String get themeSystem => 'Sistema';

  @override
  String get themeLight => 'Claro';

  @override
  String get themeDark => 'Oscuro';

  @override
  String get settingsWipeTitle => 'Borrar la bóveda tras intentos fallidos';

  @override
  String get settingsWipeSubtitle =>
      'Si alguien prueba muchas contraseñas, se borra todo. No se deshace.';

  @override
  String get settingsSyncComputerTitle => 'Sincronización';

  @override
  String get settingsSyncComputerSubtitle =>
      'Tu celular y tu computadora, en la misma red';

  @override
  String get settingsAutofillTitle => 'Autocompletar en otras apps';

  @override
  String get settingsAutofillSubtitle =>
      'SoloKey llena usuario y contraseña en apps y en el navegador';

  @override
  String get settingsBackupTitle => 'Respaldo automático';

  @override
  String get settingsBackupDaily => 'Diario';

  @override
  String get settingsBackupWeekly => 'Semanal';

  @override
  String get settingsBackupMonthly => 'Mensual';

  @override
  String settingsBackupEveryNDays(int days) {
    return 'Cada $days días';
  }

  @override
  String get settingsBackupFrequency => 'Cada cuánto';

  @override
  String get settingsBackupChooseFolder => 'Elegir carpeta';

  @override
  String get settingsBackupPassword => 'Contraseña del respaldo';

  @override
  String get settingsBackupPasswordKeep =>
      'Contraseña del respaldo (vacía para no cambiarla)';

  @override
  String get settingsLockNowTitle => 'Bloquear ahora';

  @override
  String get settingsLockNowSubtitle => 'Cierra la bóveda en este momento';

  @override
  String get settingsVersionLabel => 'Versión';

  @override
  String get settingsAboutTagline => 'Tus contraseñas, solo en tus equipos';

  @override
  String get settingsSectionShortcuts => 'Atajos de teclado';

  @override
  String get settingsGroupAccess => 'Acceso y bloqueo';

  @override
  String get settingsGroupData => 'Tus datos';

  @override
  String get settingsGroupDevices => 'Entre equipos';

  @override
  String get settingsGroupAndroid => 'En Android';

  @override
  String get settingsGroupWindows => 'En Windows';

  @override
  String get settingsHelloLabel => 'Desbloquear con Windows Hello';

  @override
  String get settingsAutoLockDetail => 'Tras ese tiempo sin usar la app';

  @override
  String get settingsClearClipboardDetail =>
      'Lo que copias se borra solo después de ese tiempo';

  @override
  String settingsBackupFolder(String name) {
    return 'En la carpeta $name';
  }

  @override
  String get settingsBackupNoFolderYet => 'Falta elegir la carpeta';

  @override
  String get settingsBackupChangeFolder => 'Cambiar carpeta';

  @override
  String get settingsBackupNeedsAll =>
      'Para activarlo, elige la carpeta y una contraseña.';

  @override
  String get settingsPasskeysNote =>
      'Las passkeys se guardan como respaldo: están en la bóveda, con el filtro de tipo.';

  @override
  String settingsWipeValue(int count) {
    return 'Tras $count intentos';
  }

  @override
  String settingsWipeConfirmTitle(int count) {
    return '¿Borrar tras $count intentos?';
  }

  @override
  String settingsWipeConfirmMessage(int count) {
    return 'Si la contraseña maestra se escribe mal $count veces seguidas, la bóveda de este equipo se borra y no se puede recuperar. Ten tu respaldo al día.';
  }

  @override
  String get settingsWipeConfirm => 'Activar';

  @override
  String get shortcutCommandPalette => 'Paleta de comandos';

  @override
  String get shortcutNewCredential => 'Nueva credencial';

  @override
  String get shortcutEditCredential => 'Editar seleccionada';

  @override
  String get shortcutLock => 'Bloquear bóveda';

  @override
  String get shortcutReset => 'Restablecer atajos';

  @override
  String get shortcutEditTitle => 'Asignar atajo';

  @override
  String get shortcutCapturePrompt => 'Pulsa la combinación de teclas…';

  @override
  String get shortcutNeedsModifier =>
      'Añade un modificador (Ctrl, Alt o Shift)';

  @override
  String get shortcutConflict => 'Esa combinación ya la usa otro atajo';

  @override
  String get shortcutCopyUsername => 'Copiar usuario';

  @override
  String get shortcutCopyPassword => 'Copiar contraseña';

  @override
  String get shortcutSearch => 'Buscar en la bóveda';

  @override
  String get shortcutHelp => 'Ver los atajos';

  @override
  String get shortcutsSheetTitle => 'Atajos de teclado';

  @override
  String get shortcutsListMove => 'Moverse en la lista';

  @override
  String get shortcutsCloseDetail => 'Cerrar el detalle';

  @override
  String get shortcutsQuickFill => 'Quick-Fill desde cualquier app';

  @override
  String get shortcutsBringFront =>
      'Traer SoloKey al frente desde cualquier app';

  @override
  String get shortcutsChange => 'Cambiar atajos';

  @override
  String get commandSearchHint => 'Busca una credencial o una acción';

  @override
  String get syncNavError => 'Falló';

  @override
  String get desktopPickCredential => 'Elige una credencial';

  @override
  String get desktopPickCredentialHint =>
      'Con ↑ ↓ te mueves en la lista y con Ctrl + / ves todos los atajos.';

  @override
  String get desktopSidebarFold => 'Plegar la barra';

  @override
  String get desktopSidebarUnfold => 'Abrir la barra';

  @override
  String get languageSystem => 'Seguir el sistema';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageEnglish => 'Inglés';

  @override
  String get splashTagline => 'Tu bóveda segura';

  @override
  String get setupSubtitle =>
      'Es la llave de tu bóveda. Elige una que recuerdes: en el siguiente paso te damos un código por si algún día la olvidas.';

  @override
  String get setupV1ConfigLost =>
      'No se pudo leer la configuración de la versión anterior. Crea una bóveda nueva e importa el respaldo que exportaste desde la 1.x.';

  @override
  String get setupMinChars => 'Mínimo 12 caracteres';

  @override
  String get setupConfirmLabel => 'Confirmar contraseña';

  @override
  String get setupPasswordsMismatch => 'Las contraseñas no coinciden';

  @override
  String get setupCreateButton => 'Crear bóveda';

  @override
  String get setupNeedUppercase => 'Incluye al menos una mayúscula';

  @override
  String get setupNeedNumber => 'Incluye al menos un número';

  @override
  String get setupNeedSymbol => 'Incluye al menos un símbolo';

  @override
  String get setupReqChars => '12+ caracteres';

  @override
  String get setupReqUppercase => 'Mayúscula';

  @override
  String get setupReqNumber => 'Número';

  @override
  String get setupReqSymbol => 'Símbolo';

  @override
  String get commonCreate => 'Crear';

  @override
  String get navAudit => 'Auditoría';

  @override
  String get navSettings => 'Ajustes';

  @override
  String get navCredentials => 'Credenciales';

  @override
  String get navFolders => 'Carpetas';

  @override
  String get navFavorites => 'Favoritas';

  @override
  String get navVault => 'Bóveda';

  @override
  String get navSecurity => 'Seguridad';

  @override
  String get filterAll => 'Todos';

  @override
  String get filterPasswords => 'Contraseñas';

  @override
  String get securityHubSubtitle => 'Herramientas para mantener tu bóveda sana';

  @override
  String get securityHubAuditDesc =>
      'Contraseñas débiles, repetidas y filtradas';

  @override
  String get securityHubGenerator => 'Generador de contraseñas';

  @override
  String get securityHubGeneratorDesc => 'Crea contraseñas fuertes y únicas';

  @override
  String get securityHubSecureFilesDesc => 'Documentos e imágenes cifradas';

  @override
  String get securityHubSyncDesc => 'Vincula este dispositivo en tu red';

  @override
  String get securityHubRecoveryDesc => 'Restablece tu contraseña maestra';

  @override
  String get generatorSheetTitle => 'Generar contraseña';

  @override
  String get commandNoResults => 'Sin resultados';

  @override
  String get commandActionsGroup => 'Acciones';

  @override
  String get commandCredentialsGroup => 'Credenciales';

  @override
  String get commandHintNavigate => 'Navegar';

  @override
  String get commandHintSelect => 'Abrir';

  @override
  String get commandHintClose => 'Cerrar';

  @override
  String get detailTotpSecret => 'Clave secreta';

  @override
  String get detailCopyCode => 'Copiar código';

  @override
  String get healthReused => 'Repetida';

  @override
  String get auditScoreTitle => 'Salud de la bóveda';

  @override
  String auditScoreIssues(int count) {
    return '$count problemas por revisar';
  }

  @override
  String get homeSearchHint => 'Buscar credenciales…';

  @override
  String get homeLockTooltip => 'Bloquear';

  @override
  String get homeFabNew => 'Nueva';

  @override
  String homeLoadError(String msg) {
    return 'Error: $msg';
  }

  @override
  String get homeEmptyVault => 'Tu bóveda está vacía';

  @override
  String get sortManual => 'Orden manual';

  @override
  String get sortTitleAsc => 'Nombre (A–Z)';

  @override
  String get sortUpdatedDesc => 'Modificadas recientemente';

  @override
  String get homeReorderStart => 'Reordenar';

  @override
  String get homeReorderDone => 'Listo';

  @override
  String get homeReorderHint => 'Arrastra desde el asa para reordenar';

  @override
  String get folderDialogTitle => 'Carpeta';

  @override
  String get folderNameLabel => 'Nombre de la carpeta';

  @override
  String get folderNameHint => 'ej. Trabajo, Sociales…';

  @override
  String get commonAccept => 'Aceptar';

  @override
  String commonErrorDetail(String msg) {
    return 'Error: $msg';
  }

  @override
  String get detailNotFound => 'Credencial no encontrada';

  @override
  String get detailRemoveFavorite => 'Quitar de favoritas';

  @override
  String get detailAddFavorite => 'Añadir a favoritas';

  @override
  String get detailViewHistory => 'Ver historial de contraseñas';

  @override
  String get detailDeleteTitle => 'Eliminar credencial';

  @override
  String detailDeleteBody(String title) {
    return '¿Eliminar \"$title\"? Esta acción no se puede deshacer.';
  }

  @override
  String get detailDeleteAuthReason => 'Verifica para eliminar esta credencial';

  @override
  String get detailRevealAuthReason =>
      'Autentifícate para revelar este secreto';

  @override
  String get detailRevealSecret => 'Revelar secreto';

  @override
  String get detailHideSecret => 'Ocultar secreto';

  @override
  String detailCopyField(String field) {
    return 'Copiar $field';
  }

  @override
  String detailHideCountdown(int seconds) {
    return 'Se oculta en ${seconds}s';
  }

  @override
  String get detailOpenSite => 'Abrir sitio';

  @override
  String get detailOpenSiteError => 'No se pudo abrir el sitio';

  @override
  String get detailPasskeyHandleNote =>
      'El identificador de la clave privada permanece cifrado en tu bóveda.';

  @override
  String get detailTotpExportQr => 'Exportar como QR';

  @override
  String get detailTotpExportQrAuthReason =>
      'Confirma que eres tú para mostrar el QR del autenticador';

  @override
  String get detailTotpExportQrTitle => 'Escanea en otro dispositivo';

  @override
  String get detailTotpExportQrWarning =>
      'Quien escanee esto podrá generar tus códigos. Manténlo privado.';

  @override
  String get fieldUsername => 'Usuario';

  @override
  String get fieldPassword => 'Contraseña';

  @override
  String get fieldWebsite => 'Sitio web';

  @override
  String get fieldNotes => 'Notas';

  @override
  String get fieldKeyType => 'Tipo de llave';

  @override
  String get fieldPrivateKey => 'Llave privada';

  @override
  String get fieldPublicKey => 'Llave pública';

  @override
  String get fieldKeyPassphrase => 'Passphrase de la llave';

  @override
  String get typePassword => 'Contraseña';

  @override
  String get typeApiKey => 'Clave de API';

  @override
  String get typeSecureNote => 'Nota segura';

  @override
  String get typeTotp => 'Autenticador (2FA)';

  @override
  String get typePasskey => 'Respaldo de Passkey';

  @override
  String get typeSshKey => 'Llave SSH';

  @override
  String get rotationMonthly => 'Mensual';

  @override
  String get rotationQuarterly => 'Cada 3 meses';

  @override
  String get rotationSemiAnnually => 'Cada 6 meses';

  @override
  String rotationCustom(int days) {
    return 'Personalizado ($days días)';
  }

  @override
  String get rotationOverdueTitle => 'Toca cambiar esta contraseña';

  @override
  String get rotationReminderTitle => 'Recordatorio de cambio';

  @override
  String rotationOverdueBody(int days) {
    return 'Debes cambiar esta contraseña. Han pasado más de $days días desde la última actualización.';
  }

  @override
  String rotationReminderBody(int days, String interval) {
    return 'Próximo cambio requerido en $days días ($interval).';
  }

  @override
  String get secretDecrypting => 'Descifrando…';

  @override
  String get secretDecryptAuthReason =>
      'Autentícate para descifrar este secreto';

  @override
  String secretDecryptError(String msg) {
    return 'Error al descifrar: $msg';
  }

  @override
  String get pinDialogTitle => 'Ingresa PIN secundario';

  @override
  String get pinDialogLabel => 'PIN secundario';

  @override
  String get totpTitle => 'Código de verificación (2FA)';

  @override
  String get totpClipboardLabel => 'Código de verificación';

  @override
  String get totpInvalid => 'Inválido';

  @override
  String get a11yFavorite => 'Favorito';

  @override
  String get a11yDoubleEncrypted => 'Con doble cifrado';

  @override
  String get historyTitle => 'Historial';

  @override
  String get historyEmpty => 'No hay contraseñas antiguas.';

  @override
  String get historyCopyTooltip => 'Copiar contraseña';

  @override
  String get historyClipboardLabel => 'Contraseña histórica';

  @override
  String get historyRestoreTooltip => 'Restaurar contraseña';

  @override
  String get historyRestoreTitle => '¿Restaurar contraseña?';

  @override
  String get historyRestoreBody =>
      'Esta acción reemplazará la contraseña actual de la credencial con esta contraseña histórica. ¿Deseas continuar?';

  @override
  String get historyRestoreConfirm => 'Restaurar';

  @override
  String get historyRestoreSuccess => 'Contraseña restaurada con éxito';

  @override
  String historyRestoreError(String msg) {
    return 'Error al restaurar la contraseña: $msg';
  }

  @override
  String get recoveryTitle => 'Recuperar acceso';

  @override
  String get recoveryCodeTitle => 'Código de recuperación';

  @override
  String get recoveryCodeDescription =>
      'Escribe el código que guardaste al crear tu bóveda. Con él eliges una contraseña maestra nueva.';

  @override
  String get recoveryEnterCode => 'Ingresa el código de recuperación';

  @override
  String get recoveryWrongCode =>
      'Código incorrecto. Verifica e intenta de nuevo.';

  @override
  String get recoveryVerifyButton => 'Verificar código';

  @override
  String get recoveryEnterNewPassword => 'Ingresa la nueva contraseña maestra';

  @override
  String get recoveryMin8 => 'La contraseña debe tener al menos 8 caracteres';

  @override
  String get recoveryPasswordUpdated =>
      'Contraseña maestra actualizada exitosamente';

  @override
  String get recoveryCodeVerified =>
      'Código verificado. Ahora establece tu nueva contraseña maestra.';

  @override
  String get recoveryNewPasswordLabel => 'Nueva contraseña maestra';

  @override
  String get recoveryResetButton => 'Restablecer contraseña maestra';

  @override
  String get recoveryCodeWarning =>
      'Solo se muestra esta vez. Guárdalo fuera de este equipo, por ejemplo en papel.';

  @override
  String get recoveryCopyCode => 'Copiar código';

  @override
  String get singleCopyTitle => 'Que SoloKey no sea tu única copia';

  @override
  String get singleCopyBody =>
      'SoloKey aún no pasa una auditoría externa. Guarda aparte, por ejemplo en papel, lo que no puedes perder: tu código de recuperación, las semillas de tus códigos 2FA y las llaves de recuperación de tus cuentas.';

  @override
  String accessStepOf(int current, int total) {
    return 'Paso $current de $total';
  }

  @override
  String get recoveryStepEnterCode => 'Ingresa tu código de recuperación';

  @override
  String get recoveryStepNewPassword => 'Define una nueva contraseña maestra';

  @override
  String get setupStepCreate => 'Crea tu contraseña maestra';

  @override
  String get setupStepSaveCode => 'Guarda tu código de recuperación';

  @override
  String get setupStepImport => 'Trae tus contraseñas';

  @override
  String get setupCodeIntro =>
      'Si olvidas tu contraseña maestra, este código es la única forma de volver a entrar.';

  @override
  String setupCodeConfirmLabel(int group) {
    return 'Escribe el grupo $group del código';
  }

  @override
  String get setupCodeConfirmHelp => 'Así sabemos que lo guardaste bien.';

  @override
  String setupCodeConfirmWrong(int group) {
    return 'No coincide con el grupo $group. Revisa el código.';
  }

  @override
  String get setupCodeConfirmButton => 'Confirmar y seguir';

  @override
  String get setupImportBody =>
      '¿Usabas otro gestor de contraseñas? Puedes traerlas ahora o más tarde desde Ajustes.';

  @override
  String get setupImportButton => 'Importar contraseñas';

  @override
  String get setupImportDone => 'Entrar a mi bóveda';

  @override
  String get unlockUseSecureKeyboard => 'Usar el teclado seguro';

  @override
  String get autofillOnboardingTitle => 'Autocompletado';

  @override
  String get autofillActiveTitle => '¡SoloKey está activo!';

  @override
  String get autofillEnableTitle => 'Activa el autocompletado';

  @override
  String get autofillActiveDesc =>
      'SoloKey completará automáticamente tus contraseñas en cualquier app o navegador de tu dispositivo.';

  @override
  String get autofillEnableDesc =>
      'Permite que SoloKey complete tus contraseñas automáticamente en apps y navegadores.';

  @override
  String get autofillOpenSettings => 'Abrir ajustes de Autocompletado';

  @override
  String get autofillVerifyStatus => 'Ya lo activé, verificar estado';

  @override
  String get autofillFeatureDetection =>
      'Detecta solo los formularios de inicio de sesión';

  @override
  String get autofillFeatureBiometric =>
      'Pide tu huella antes de rellenar (biometría)';

  @override
  String get autofillFeatureNeverExposed =>
      'Credenciales nunca expuestas al SO';

  @override
  String get autofillStatusActive => 'Activo';

  @override
  String get autofillStatusInactive => 'Inactivo';

  @override
  String get autofillStep1Title => 'Toca \"Abrir ajustes de Autocompletado\"';

  @override
  String get autofillStep1Sub => 'Se abrirá la configuración del sistema';

  @override
  String get autofillStep2Title => 'Selecciona \"SoloKey\" como proveedor';

  @override
  String get autofillStep2Sub => 'Busca SoloKey en la lista de apps';

  @override
  String get autofillStep3Title => 'Confirma y regresa a la app';

  @override
  String get autofillStep3Sub => 'El autocompletado quedará activado';

  @override
  String get quickFillTitle => 'Quick-Fill';

  @override
  String get quickFillSearchHint => 'Busca una credencial';

  @override
  String get quickFillCopyPassword => 'Copiar contraseña';

  @override
  String get commonGotIt => 'Entendido';

  @override
  String get auditTitle => 'Auditoría de Seguridad';

  @override
  String get auditAnalysisTitle => 'Análisis de Seguridad';

  @override
  String get auditAnalysisDesc =>
      'SoloKey analiza tus credenciales localmente para identificar contraseñas débiles, cortas, reutilizadas o antiguas.';

  @override
  String get auditBreachCheck => 'Verificar filtraciones (online)';

  @override
  String get auditPrivateBadge => 'PRIVADO';

  @override
  String get auditBreachDesc =>
      'Revisa en HaveIBeenPwned si tus contraseñas aparecen en filtraciones, sin enviar nunca tu contraseña.';

  @override
  String get auditAllGoodTitle => '¡Todo en orden!';

  @override
  String get auditAllGoodDesc => 'No se encontraron problemas en tu bóveda.';

  @override
  String get auditSeverityCritical => 'Crítico';

  @override
  String get auditSeverityWarning => 'Advertencia';

  @override
  String get auditSeverityInfo => 'Info';

  @override
  String get passkeyDomain => 'Dominio (RP ID)';

  @override
  String get passkeyService => 'Servicio';

  @override
  String get passkeyVerification => 'Verificación';

  @override
  String get passkeyVerificationRequired => 'Requerida (Biométrico / PIN)';

  @override
  String get passkeyVerificationOptional => 'Opcional';

  @override
  String get passkeyCredentialId => 'Credential ID';

  @override
  String get passkeyCredentialIdCopied => 'Credential ID copiado';

  @override
  String get passkeyIconLabel => 'Passkey';

  @override
  String get passkeyRegistered => 'Registrada';

  @override
  String get passkeyPrivateKeyNote =>
      'La clave privada nunca sale del dispositivo. Solo la información de identificación está almacenada.';

  @override
  String get formNewTitle => 'Nueva credencial';

  @override
  String get formEditTitle => 'Editar credencial';

  @override
  String get formCreated => 'Credencial creada';

  @override
  String get formSaved => 'Cambios guardados';

  @override
  String get formSaveChanges => 'Guardar cambios';

  @override
  String get formCreateCredential => 'Crear credencial';

  @override
  String get formFieldRequired => 'Campo requerido';

  @override
  String get formErrPinRequiredEnable =>
      'Debes ingresar un PIN secundario para el cifrado doble';

  @override
  String get formErrPinRequiredDisable =>
      'Ingresa el PIN secundario para desactivar el cifrado doble';

  @override
  String get formQrNotTotp => 'El código QR no es de un autenticador.';

  @override
  String get formQrScanned => 'Código QR escaneado con éxito';

  @override
  String get formQrNoSecret => 'No se encontró una clave secreta en el QR.';

  @override
  String get formQrReadError => 'Error al leer el código QR.';

  @override
  String get formSshGenerated => 'Llaves SSH generadas (Ed25519)';

  @override
  String get formSshGenError => 'Error al generar la llave SSH.';

  @override
  String get formCustomFieldsTitle => 'Campos Personalizados';

  @override
  String get formNoCustomFields => 'No hay campos personalizados.';

  @override
  String get formAddField => 'Añadir campo';

  @override
  String get formEditField => 'Editar campo';

  @override
  String get formNewCustomField => 'Nuevo campo personalizado';

  @override
  String get formFieldNameLabel => 'Nombre del campo';

  @override
  String get formFieldNameHint => 'ej. PIN, Pregunta de Seguridad';

  @override
  String get formNameRequired => 'Nombre requerido';

  @override
  String get formFieldValueLabel => 'Valor del campo';

  @override
  String get formFieldValueHint => 'ej. 1234, Ciudad natal';

  @override
  String get formValueRequired => 'Valor requerido';

  @override
  String get formSecretField => 'Campo secreto';

  @override
  String get formSecretBadge => 'SECRETO';

  @override
  String get formSecretFieldSub =>
      'Ocultará el valor por defecto en los detalles.';

  @override
  String get formAdd => 'Agregar';

  @override
  String get formSectionIdentification => 'Identificación';

  @override
  String get formTitleLabel => 'Título';

  @override
  String get formSectionContent => 'Contenido';

  @override
  String get formSectionNotes => 'Notas';

  @override
  String get formSecureContentLabel => 'Contenido seguro';

  @override
  String get formNotesLabel => 'Notas adicionales';

  @override
  String get formSecureContentHint => 'Escribe tu nota privada aquí…';

  @override
  String get formNotesHint => 'Opcional — agregar contexto o recordatorios';

  @override
  String get formContentRequired => 'El contenido es requerido';

  @override
  String get formSectionOrganization => 'Organización';

  @override
  String get formFolderLabel => 'Carpeta';

  @override
  String get formMainVault => 'Bóveda principal';

  @override
  String get formHintPassword => 'ej. Netflix, GitHub, Gmail';

  @override
  String get formHintApiKey => 'ej. OpenAI, Stripe, AWS';

  @override
  String get formHintSecureNote =>
      'ej. Llaves del servidor, frase de recuperación';

  @override
  String get formHintTotp => 'ej. GitHub 2FA, Google';

  @override
  String get formHintPasskey => 'ej. google.com Passkey';

  @override
  String get formHintSshKey => 'ej. Servidor de producción, GitHub';

  @override
  String get formSectionLogin => 'Credenciales de acceso';

  @override
  String get formUserEmailLabel => 'Usuario / Email';

  @override
  String get formUserEmailHint => 'usuario@ejemplo.com';

  @override
  String get formWebsiteLabel => 'Sitio web / URL';

  @override
  String get formWebsiteHint => 'https://ejemplo.com';

  @override
  String get formSectionApi => 'Detalles de la API';

  @override
  String get formServiceNameLabel => 'Nombre del servicio';

  @override
  String get formServiceNameHint => 'ej. OpenAI, Stripe, Supabase';

  @override
  String get formApiKeyLabel => 'Clave de API';

  @override
  String get formEndpointLabel => 'Dirección del servicio (URL)';

  @override
  String get formScopesLabel => 'Permisos / Scopes';

  @override
  String get formSection2fa => 'Configuración 2FA';

  @override
  String get formTotpDesc =>
      'Escribe la clave secreta que te da el sitio al activar la verificación en dos pasos, o escanea su código QR.';

  @override
  String get formScanQr => 'Escanear código QR';

  @override
  String get formScanQrScreen => 'Escanear QR de la pantalla';

  @override
  String get formQrScreenNoQr => 'No se encontró un código QR en la captura.';

  @override
  String get formQrScreenError => 'No se pudo capturar la pantalla.';

  @override
  String get formOrManually => 'o ingresa manualmente';

  @override
  String get formAccountIssuerLabel => 'Cuenta / Emisor';

  @override
  String get formAccountIssuerHint => 'ej. GitHub, Google, AWS';

  @override
  String get formTotpSecretLabel => 'Clave secreta';

  @override
  String get formSectionPasskey => 'Passkey';

  @override
  String get formPasskeyDesc =>
      'Las passkeys se crean en cada sitio web, desde tu celular o tu computadora.';

  @override
  String get formPasskeyHint =>
      'SoloKey guarda aquí un respaldo cifrado de sus datos.';

  @override
  String get formSectionSsh => 'Llave SSH';

  @override
  String get formGenerateSsh => 'Generar llaves SSH (Ed25519)';

  @override
  String get formPrivateKeyRequired => 'La llave privada es requerida';

  @override
  String get formPublicKeyOptional => 'Llave Publica (Opcional)';

  @override
  String get formKeyPassphraseOptional => 'Passphrase de la Llave (Opcional)';

  @override
  String get formSectionDoubleEnc => 'Cifrado doble';

  @override
  String get formEnableDoubleEnc => 'Activar cifrado doble';

  @override
  String get formDoubleEncDesc =>
      'Pide un PIN extra para ver los secretos de este registro.';

  @override
  String get formPinSecondaryEditLabel =>
      'PIN secundario (vacío para no cambiarlo)';

  @override
  String get formPinSecondaryLabel => 'PIN Secundario';

  @override
  String get formPinSecondaryRequired => 'El PIN secundario es requerido';

  @override
  String get formBiometricUnlock => 'Desbloqueo con huella o rostro';

  @override
  String get formBiometricUnlockSub =>
      'Guarda el PIN cifrado para abrirlo rápido con tu huella o tu rostro.';

  @override
  String get formSectionRotation => 'Recordatorio de Rotación';

  @override
  String get formRotationLabel => 'Recordar cambiar contraseña';

  @override
  String get formRotNone => 'No recordar';

  @override
  String get formRotMonthly => 'Cada mes';

  @override
  String get formRotCustom => 'Personalizado (días)';

  @override
  String get formCustomDaysLabel => 'Días para recordar';

  @override
  String get formCustomDaysRequired => 'Debe ingresar el número de días';

  @override
  String get formCustomDaysInvalid => 'Ingrese un número válido de días';

  @override
  String get formDiscardTitle => '¿Descartar cambios?';

  @override
  String get formDiscardMessage =>
      'Tienes cambios sin guardar. Si sales ahora se perderan.';

  @override
  String get formDiscardKeep => 'Seguir editando';

  @override
  String get formDiscardLeave => 'Descartar';

  @override
  String get formErrInvalidUrl => 'Escribe una dirección web válida';

  @override
  String get formErrInvalidTotp =>
      'Clave secreta no válida: solo letras de la A a la Z y números del 2 al 7';

  @override
  String get formPasteTotp => 'Pegar enlace del autenticador';

  @override
  String get formPasteApplied => 'Autenticador rellenado desde el portapapeles';

  @override
  String get formPasteNoOtpauth =>
      'El portapapeles no tiene un enlace de autenticador (otpauth://)';

  @override
  String get formGenerate => 'Generar';

  @override
  String get formGenerateTooltip => 'Generar una contraseña';

  @override
  String get formTypeLabel => 'Tipo';

  @override
  String get formFavorite => 'Favorita';

  @override
  String get formMoreOptions => 'Más opciones';

  @override
  String get formMoreOptionsHint =>
      'Campos propios, PIN extra y recordatorio de cambio';

  @override
  String get formMoreOptionsHintNoRotation => 'Campos propios y PIN extra';

  @override
  String get formPinDigitsOnly => 'Solo números';

  @override
  String get qrScanHint => 'Apunta la cámara al código QR';

  @override
  String get qrScanInvalid => 'Este código QR no sirve aquí';

  @override
  String get folderDeleteKeepsItems => 'Lo de adentro no se borra';

  @override
  String folderDeleteMoveTo(String name) {
    return 'Pasar lo de adentro a \"$name\"';
  }

  @override
  String get vaultPickFolderTitle => 'Ver una carpeta';

  @override
  String get vaultPickFolderAll => 'Toda la bóveda';

  @override
  String vaultMoveTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Mover $count a una carpeta',
      one: 'Mover a una carpeta',
    );
    return '$_temp0';
  }

  @override
  String vaultMovedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se movieron $count a la carpeta',
      one: 'Se movió a la carpeta',
    );
    return '$_temp0';
  }

  @override
  String get vaultSelect => 'Elegir';

  @override
  String vaultSelectedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elegidas',
      one: '1 elegida',
      zero: 'Ninguna elegida',
    );
    return '$_temp0';
  }

  @override
  String get vaultSelectAll => 'Elegir todas';

  @override
  String get sidebarFoldersEmpty => 'Aún no hay carpetas';

  @override
  String securityScoreLabel(int score) {
    return 'Puntaje $score de 100';
  }

  @override
  String get securityGroupBreached => 'Comprometidas';

  @override
  String get securityGroupWeak => 'Débiles';

  @override
  String get securityGroupReused => 'Repetidas';

  @override
  String get securityGroupRotation => 'Por cambiar';

  @override
  String get securityGroupSound => 'Sanas';

  @override
  String get securityGroupEmpty => 'Nada en este grupo';

  @override
  String get securityShowAll => 'Ver todas';

  @override
  String securityVerdictBreached(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cambia primero las $count comprometidas',
      one: 'Cambia primero la comprometida',
    );
    return '$_temp0';
  }

  @override
  String securityVerdictWeak(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Refuerza las $count contraseñas débiles',
      one: 'Refuerza la contraseña débil',
    );
    return '$_temp0';
  }

  @override
  String securityVerdictReused(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count contraseñas se repiten entre cuentas',
      one: 'Una contraseña se repite en otra cuenta',
    );
    return '$_temp0';
  }

  @override
  String securityVerdictRotation(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count contraseñas tocan cambiarse',
      one: 'Una contraseña toca cambiarla',
    );
    return '$_temp0';
  }

  @override
  String get securityVerdictAllGood => 'Todo en orden';

  @override
  String get securityCheckedOffline =>
      'Revisado en este equipo, sin buscar filtraciones en línea';

  @override
  String get securityCheckedOnline =>
      'Revisado en este equipo y contra filtraciones conocidas';

  @override
  String securityReasonBreached(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'En $count filtraciones',
      one: 'En una filtración',
    );
    return '$_temp0';
  }

  @override
  String get securityReasonShort => 'Muy corta';

  @override
  String get securityReasonNoPassword => 'Sin contraseña';

  @override
  String securityReasonRotation(num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Venció hace $days días',
      one: 'Venció hace 1 día',
      zero: 'Vence hoy',
    );
    return '$_temp0';
  }

  @override
  String securityReasonStale(num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Sin cambiar en $days días',
    );
    return '$_temp0';
  }

  @override
  String get securityOnlineTitle => 'Filtraciones en línea';

  @override
  String get securityOnlineToggle => 'Buscar filtraciones en línea';

  @override
  String get securityOnlineDetail =>
      'Pregunta a Have I Been Pwned si tus contraseñas aparecieron en una filtración';

  @override
  String get securityOnlineFootnote =>
      'Solo sale el inicio de la huella (hash) de cada contraseña, nunca la contraseña. Apagado, nada sale del equipo.';

  @override
  String get securityToolsTitle => 'Herramientas';

  @override
  String get securityGeneratorCopy => 'Copiar';

  @override
  String get formDupTitle => 'Posible duplicado';

  @override
  String formDupMessage(String title) {
    return '\"$title\" ya usa este usuario. ¿Guardar de todos modos?';
  }

  @override
  String get formDupReview => 'Revisar';

  @override
  String get formDupSaveAnyway => 'Guardar de todos modos';

  @override
  String get commonLoading => 'Cargando…';

  @override
  String get folderNewSubfolder => 'Nueva subcarpeta';

  @override
  String get folderDeleteTitle => 'Eliminar carpeta';

  @override
  String folderDeleteKeepBody(String name) {
    return 'Se quita \"$name\". Sus subcarpetas y credenciales no se borran: elige a dónde pasan.';
  }

  @override
  String get folderDeleteMoveToParent => 'Mover contenido a la carpeta padre';

  @override
  String get folderDeleteMoveToVault => 'Pasar lo de adentro a la bóveda';

  @override
  String get folderDeleted => 'Se quitó la carpeta';

  @override
  String get folderRename => 'Renombrar';

  @override
  String get folderRenameTitle => 'Renombrar carpeta';

  @override
  String get folderNewNameLabel => 'Nuevo nombre';

  @override
  String get folderCreateSubfolder => 'Crear subcarpeta';

  @override
  String get folderEmptyTitle => 'Carpeta Vacía';

  @override
  String get folderEmptyDesc => 'No hay subcarpetas ni credenciales aquí.';

  @override
  String get folderNew => 'Nueva carpeta';

  @override
  String get folderAddSubfolder => 'Añadir subcarpeta';

  @override
  String folderItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementos',
      one: '1 elemento',
      zero: 'Sin elementos',
    );
    return '$_temp0';
  }

  @override
  String get folderColorTitle => 'Color';

  @override
  String get folderEditTitle => 'Editar carpeta';

  @override
  String get folderTreeHint =>
      'Usa las flechas para navegar por las carpetas; pulsa el botón de menú para acciones.';

  @override
  String get folderSelectTitle => 'Seleccionar Carpeta';

  @override
  String get folderNewRootShort => 'Nueva raíz';

  @override
  String get folderNoneMainVault => 'Ninguna (Bóveda principal)';

  @override
  String get favoriteToggleLabel => 'Marcar como favorita';

  @override
  String get commonEdit => 'Editar';

  @override
  String get cardCopyUser => 'Copiar Usuario';

  @override
  String get cardCopyPassword => 'Copiar Contraseña';

  @override
  String get cardCopyPasswordAuthReason =>
      'Autentícate para copiar la contraseña';

  @override
  String get cardMoveToFolder => 'Mover a carpeta';

  @override
  String get cardNoFolder => 'Sin carpeta';

  @override
  String get cardMovedSuccess => 'Credencial movida con éxito';

  @override
  String get typeSelNote => 'Nota';

  @override
  String get typeSelTotp => 'Autenticador';

  @override
  String get typeSelPasskey => 'Passkey';

  @override
  String get genRegenerate => 'Regenerar';

  @override
  String get genLengthLabel => 'Largo';

  @override
  String get genLengthHint => 'Desliza de 8 a 64 o escribe hasta 256';

  @override
  String get genGeneratedPassword => 'Contraseña generada';

  @override
  String get genUseAndCopy => 'Usar y Copiar';

  @override
  String get strengthWeak => 'Débil';

  @override
  String get strengthFair => 'Regular';

  @override
  String get strengthGood => 'Buena';

  @override
  String get strengthStrong => 'Fuerte';

  @override
  String clipboardCopiedClears(String label, int seconds) {
    return '$label copiado · se limpia en ${seconds}s';
  }

  @override
  String get passwordRowGeneratorTooltip => 'Generador de claves';

  @override
  String get keyboardSpace => 'Espacio';

  @override
  String get settingsBackupCreateTitle => 'Crear respaldo';

  @override
  String get settingsBackupCreateSubtitle =>
      'Una copia cifrada de tu bóveda en un archivo';

  @override
  String get settingsImportTitle => 'Importar';

  @override
  String get settingsImportSubtitle =>
      'De un respaldo de SoloKey o de otra app';

  @override
  String get backupWhatTitle => '¿Qué va en el respaldo?';

  @override
  String get backupWhatSubtitle => 'Lo normal es toda la bóveda.';

  @override
  String get backupAll => 'Toda la bóveda';

  @override
  String get backupSomeFolders => 'Solo algunas carpetas';

  @override
  String get backupPickFolders => 'Toca las carpetas que van.';

  @override
  String backupFolderCount(String name, int count) {
    return '$name · $count';
  }

  @override
  String get backupNothingPicked => 'Elige al menos una carpeta.';

  @override
  String get backupStale => 'Hace tiempo que no creas un respaldo.';

  @override
  String get backupPasswordTitle => 'Ponle una contraseña';

  @override
  String get backupPasswordSubtitle =>
      'La pedirá al abrirlo en cualquier equipo. Si la olvidas, el respaldo no se abre.';

  @override
  String get backupPasswordRepeat => 'Repite la contraseña';

  @override
  String get backupPasswordMismatch => 'Las dos contraseñas no coinciden.';

  @override
  String get backupCreate => 'Crear respaldo';

  @override
  String get backupDoneTitle => 'Respaldo listo';

  @override
  String get backupDoneShared =>
      'Guárdalo en un lugar seguro, fuera de este equipo.';

  @override
  String get flowNext => 'Siguiente';

  @override
  String get flowDone => 'Listo';

  @override
  String get importFromTitle => '¿De dónde vienen?';

  @override
  String get importFromSubtitle => 'Nada se guarda hasta que elijas qué entra.';

  @override
  String get importFromBackup => 'Un respaldo de SoloKey';

  @override
  String get importFromBackupDetail => 'Un archivo .skvault, con su contraseña';

  @override
  String get importFromCsv => 'Contraseñas de otra app';

  @override
  String get importFromCsvDetail =>
      'Un CSV de Chrome, Firefox, Bitwarden o 1Password';

  @override
  String get importFromOtp => 'Autenticadores';

  @override
  String get importFromOtpDetail => 'Un archivo con enlaces otpauth://';

  @override
  String get importChooseFile => 'Elegir el archivo';

  @override
  String get importWhatTitle => '¿Qué entra?';

  @override
  String importWhatSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'El archivo trae $count elementos.',
      one: 'El archivo trae 1 elemento.',
    );
    return '$_temp0';
  }

  @override
  String importSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entradas no se entendieron y no entran.',
      one: '1 entrada no se entendió y no entra.',
    );
    return '$_temp0';
  }

  @override
  String get importModeMerge => 'Sumar a lo que tengo';

  @override
  String get importModeReplace => 'Reemplazar todo';

  @override
  String get importModeReplaceDetail =>
      'Borra lo que hay en la bóveda y deja solo lo del archivo.';

  @override
  String get importNothing => 'El archivo no trae nada que SoloKey entienda.';

  @override
  String get importDoneTitle => 'Importación lista';

  @override
  String get transferErrNoPassword => 'Falta la contraseña.';

  @override
  String get transferErrWrongPassword =>
      'La contraseña no es la del respaldo, o el archivo está dañado.';

  @override
  String get transferErrLegacy =>
      'Este respaldo es de la v1 y solo se abre en la bóveda de la que salió.';

  @override
  String get transferErrNewer =>
      'El respaldo es de una versión más nueva de SoloKey. Actualiza la app.';

  @override
  String get transferErrCorrupt =>
      'El archivo no es un respaldo de SoloKey o está dañado.';

  @override
  String get transferErrUnreadable =>
      'El archivo no se puede leer: debe ser texto UTF-8 de hasta 16 MiB.';

  @override
  String get transferErrLocked => 'La bóveda está bloqueada.';

  @override
  String transferErrOther(String detail) {
    return 'No se pudo: $detail';
  }

  @override
  String get transferTypePasswords => 'Contraseñas';

  @override
  String get transferTypeApiKeys => 'Claves de API';

  @override
  String get transferTypeSecureNotes => 'Notas seguras';

  @override
  String get transferTypeTotp => 'Autenticadores';

  @override
  String get transferTypePasskeys => 'Passkeys';

  @override
  String get transferTypeSshKeys => 'Llaves SSH';

  @override
  String get transferOverwriteTitle => '¿Sobrescribir bóveda?';

  @override
  String get transferOverwriteBody =>
      'Esta acción eliminará TODAS las credenciales actuales y las reemplazará con las del archivo. Esta operación no se puede deshacer.';

  @override
  String get transferOverwriteConfirm => 'Sobrescribir';

  @override
  String get transferEncryptionInfo =>
      'El archivo va cifrado: solo quien conozca la contraseña de exportación puede abrirlo.';

  @override
  String transferSavedTo(String path) {
    return 'Guardado en: $path';
  }

  @override
  String transferSummary(int creds, int folders) {
    return '$creds credenciales · $folders carpetas';
  }

  @override
  String get transferBackupPasswordLabel => 'Contraseña del respaldo';

  @override
  String get transferImportPasswordInfo =>
      'Escribe la contraseña que usaste al exportar. Si el respaldo es de este mismo equipo, puedes dejarla vacía.';

  @override
  String get transferImportModeLabel => 'Modo de importación';

  @override
  String get transferOtpauthNone =>
      'Ese archivo no tiene autenticadores (enlaces otpauth://)';

  @override
  String get transferOtpauthMigrationUnsupported =>
      'Los QR de exportación de Google Authenticator no son compatibles. Exporta cada cuenta por separado.';

  @override
  String transferDuplicatesWarning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count elementos seleccionados ya existen en tu bóveda',
      one: '1 elemento seleccionado ya existe en tu bóveda',
    );
    return '$_temp0';
  }

  @override
  String get transferNoFolder => 'Sin carpeta';

  @override
  String get transferSectionTypes => 'Tipos de credencial';

  @override
  String get transferSectionFolders => 'Carpetas';

  @override
  String get transferImportConfirm => 'Importar selección';

  @override
  String get transferNothingSelected =>
      'Selecciona al menos un elemento para importar';

  @override
  String get commonSearch => 'Buscar…';

  @override
  String get navSync => 'Sincronizar';

  @override
  String get desktopNewFolderTooltip => 'Nueva carpeta';

  @override
  String get desktopNewCredentialTooltip => 'Nueva credencial';

  @override
  String get trayShowVault => 'Mostrar bóveda';

  @override
  String get trayExit => 'Salir';

  @override
  String get navSecureFiles => 'Archivos seguros';

  @override
  String get secureFilesTitle => 'Archivos seguros';

  @override
  String get secureFilesOpen => 'Abrir';

  @override
  String get secureFilesDropLine =>
      'También puedes arrastrarlos a esta ventana.';

  @override
  String get secureFilesEmptyTitle => 'Sin archivos';

  @override
  String get secureFilesEmptyDesc =>
      'Guarda llaves SSH privadas, credentials.json o cualquier otro archivo, cifrado con tu contraseña maestra.';

  @override
  String get secureFilesAdd => 'Añadir archivo';

  @override
  String get secureFilesExport => 'Guardar copia';

  @override
  String get secureFilesDelete => 'Borrar';

  @override
  String get secureFilesAuthReason =>
      'Verifica tu identidad para acceder al archivo';

  @override
  String get secureFilesDeleteConfirmTitle => '¿Eliminar archivo?';

  @override
  String secureFilesDeleteConfirmBody(String name) {
    return '¿Eliminar \"$name\"? Esto borra permanentemente el archivo cifrado.';
  }

  @override
  String get secureFilesDeleted => 'Archivo eliminado';

  @override
  String get secureFilesSaved => 'Archivo guardado';

  @override
  String secureFilesAddedSummary(String name) {
    return 'Añadido $name';
  }

  @override
  String secureFilesAddError(String msg) {
    return 'No se pudo añadir el archivo: $msg';
  }

  @override
  String secureFilesExportError(String msg) {
    return 'No se pudo exportar el archivo: $msg';
  }

  @override
  String get secureFilesRename => 'Renombrar';

  @override
  String get secureFilesRenameTitle => 'Renombrar archivo';

  @override
  String get secureFilesSearchHint => 'Buscar archivos…';

  @override
  String get secureFilesSortRecent => 'Recientes';

  @override
  String get secureFilesSortName => 'Nombre';

  @override
  String get secureFilesSortSize => 'Tamaño';

  @override
  String get secureFilesEditNote => 'Editar nota';

  @override
  String get secureFilesNoteHint =>
      'Nota (no cifrada; no pongas secretos aquí)';

  @override
  String get secureFilesNoResults => 'Sin resultados para tu búsqueda';

  @override
  String get secureFilesMove => 'Mover a carpeta';

  @override
  String get secureFilesMoveTitle => 'Mover a carpeta';

  @override
  String get secureFilesFavorite => 'Favorito';

  @override
  String get secureFilesDropHint =>
      'Suelta los archivos aquí para guardarlos cifrados';

  @override
  String secureFilesAddedCount(int count) {
    return 'Agregados $count archivo(s)';
  }

  @override
  String secureFilesTooLarge(String name, String limit) {
    return '\"$name\" supera el límite de $limit y se omitió';
  }

  @override
  String secureFilesSkippedLarge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count archivos omitidos (muy grandes)',
      one: '1 archivo omitido (muy grande)',
    );
    return '$_temp0';
  }

  @override
  String secureFilesProcessing(int done, int total) {
    return 'Cifrando $done de $total…';
  }

  @override
  String secureFilesPreviewError(String msg) {
    return 'No se pudo previsualizar el archivo: $msg';
  }

  @override
  String get secureFilesPreviewUnsupported =>
      'Este archivo no se puede mostrar como imagen.';

  @override
  String secureFilesFileTypeLabel(String type) {
    return 'Archivo $type';
  }

  @override
  String get secureFilesFileGeneric => 'Archivo';

  @override
  String get relativeNow => 'hace un momento';

  @override
  String relativeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count min',
      one: 'hace 1 min',
    );
    return '$_temp0';
  }

  @override
  String relativeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count h',
      one: 'hace 1 h',
    );
    return '$_temp0';
  }

  @override
  String relativeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count d',
      one: 'hace 1 d',
    );
    return '$_temp0';
  }

  @override
  String get homeNoHidden => 'No tienes credenciales ocultas';

  @override
  String get detailHide => 'Ocultar';

  @override
  String get detailUnhide => 'Mostrar en la lista';

  @override
  String get detailHidden => 'Credencial oculta de la lista principal';

  @override
  String get detailUnhidden => 'Credencial visible de nuevo';

  @override
  String get unlockApprovalSent =>
      'Solicitud enviada a tu celular. Apruebala alli para desbloquear.';

  @override
  String get unlockApprovalNoDevice =>
      'No hay un celular conectado. Abre SoloKey en tu celular en la misma red Wi-Fi.';

  @override
  String get syncTitle => 'Sincronización';

  @override
  String get syncV1Title => 'Vuelve a vincular tus equipos';

  @override
  String get syncV1Message =>
      'Este equipo estaba vinculado con SoloKey 1. SoloKey 2 usa una conexión nueva: vincúlalos otra vez con el QR.';

  @override
  String get syncPeerV1 =>
      'El otro equipo tiene SoloKey 1. Actualiza los dos a SoloKey 2 para sincronizar.';

  @override
  String get syncPeerOther =>
      'El otro equipo tiene otra versión de SoloKey. Actualiza los dos a la misma para sincronizar.';

  @override
  String get syncPeerV2Reply =>
      'La computadora tiene SoloKey 2. Actualiza este equipo a SoloKey 2 para sincronizar.';

  @override
  String get syncLinkedTitle => 'Vinculado';

  @override
  String syncLastSync(String when) {
    return 'Última sincronización: $when';
  }

  @override
  String get syncNeverSynced => 'Todavía no se sincroniza';

  @override
  String get syncNow => 'Sincronizar ahora';

  @override
  String get syncSyncing => 'Sincronizando…';

  @override
  String syncNowRequested(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se pidió la sincronización a $count celulares',
      one: 'Se pidió la sincronización a 1 celular',
    );
    return '$_temp0';
  }

  @override
  String get syncNowNoDevices =>
      'No hay celulares conectados. Abre SoloKey en el celular, en la misma red Wi-Fi.';

  @override
  String get syncDone => 'Listo: los dos equipos quedaron iguales.';

  @override
  String get syncDevicesTitle => 'Dispositivos';

  @override
  String get syncNoDevices =>
      'Ningún celular conectado ahora. Se conecta solo al abrir SoloKey en la misma red Wi-Fi.';

  @override
  String get syncDeviceConnected => 'Conectado';

  @override
  String get syncDeviceSyncing => 'Sincronizando';

  @override
  String get syncDeviceSynced => 'Al día';

  @override
  String get syncDeviceOffline => 'Sin conexión';

  @override
  String get syncLastRoundTitle => 'Lo último que se sincronizó';

  @override
  String get syncRelativeNow => 'hace un momento';

  @override
  String syncRelativeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count min',
      one: 'hace 1 min',
    );
    return '$_temp0';
  }

  @override
  String syncRelativeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count h',
      one: 'hace 1 h',
    );
    return '$_temp0';
  }

  @override
  String syncRelativeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'hace $count días',
      one: 'hace 1 día',
    );
    return '$_temp0';
  }

  @override
  String syncFrom(String when, String device) {
    return '$when, desde $device';
  }

  @override
  String syncCountAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nuevas',
      one: '1 nueva',
    );
    return '$_temp0';
  }

  @override
  String syncCountUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cambiadas',
      one: '1 cambiada',
    );
    return '$_temp0';
  }

  @override
  String syncCountRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count borradas',
      one: '1 borrada',
    );
    return '$_temp0';
  }

  @override
  String get syncNoChanges => 'Sin cambios: ya estaban iguales';

  @override
  String get syncHistoryTitle => 'Sincronizaciones recientes';

  @override
  String get syncActionAdded => 'Nueva';

  @override
  String get syncActionUpdated => 'Cambiada';

  @override
  String get syncActionRemoved => 'Borrada';

  @override
  String get syncKindCredential => 'Credencial';

  @override
  String get syncKindFolder => 'Carpeta';

  @override
  String get syncKindFile => 'Archivo';

  @override
  String get syncLinkPhoneTitle => 'Vincular un celular';

  @override
  String get syncLinkAnotherPhone => 'Vincular otro celular';

  @override
  String get syncQrHelp =>
      'En el celular abre SoloKey, ve a Ajustes, Sincronización y toca Escanear QR.';

  @override
  String syncQrExpiresIn(String time) {
    return 'Caduca en $time';
  }

  @override
  String syncQrAddress(String ip, int port) {
    return '$ip · puerto $port';
  }

  @override
  String get syncQrPreparing => 'Preparando el código…';

  @override
  String get syncQrExpired => 'El código caducó';

  @override
  String get syncQrExpiredDetail =>
      'Cada código sirve 10 minutos. Pide uno nuevo para vincular.';

  @override
  String get syncQrUsed => 'Listo, el celular quedó vinculado';

  @override
  String get syncQrUsedDetail =>
      'Cada código sirve una vez. Para otro celular, pide uno nuevo.';

  @override
  String get syncQrNew => 'QR nuevo';

  @override
  String get syncQrShow => 'Mostrar QR';

  @override
  String get syncQrReconnectNote =>
      'Al pedir un QR nuevo, los celulares conectados se reconectan solos.';

  @override
  String get syncLinkDeviceTitle => 'Vincular con otro equipo';

  @override
  String get syncLinkAnotherDevice => 'Vincular otro equipo';

  @override
  String get syncLinkDeviceHelp =>
      'Escanea el QR que muestra tu computadora en Sincronización. Entre dos celulares, uno toca Mostrar mi QR y el otro lo escanea.';

  @override
  String get syncShowMyQr => 'Mostrar mi QR';

  @override
  String get syncQrHelpPhone =>
      'En el otro celular abre SoloKey, ve a Sincronización y toca Escanear QR. Deja esta pantalla abierta mientras sincronizan.';

  @override
  String get syncNoDevicesPhone =>
      'Ningún celular conectado ahora. Abre Sincronización en los dos, en la misma red Wi-Fi.';

  @override
  String get syncScanQr => 'Escanear QR';

  @override
  String get syncConnecting => 'Conectando de forma segura…';

  @override
  String get syncPairFailed => 'No se pudo vincular';

  @override
  String get syncPairFailedToken =>
      'El código ya se usó o caducó. Pide un QR nuevo en la computadora.';

  @override
  String get syncBadQr => 'Ese QR no es de SoloKey.';

  @override
  String get syncServerFailed =>
      'No se pudo preparar el código. Revisa que estés conectado a una red.';

  @override
  String get syncCouldNotConnect =>
      'No se pudo conectar con la computadora. Revisa que esté encendida y en la misma red Wi-Fi.';

  @override
  String get syncNotPairedYet =>
      'Todavía no está vinculado. Escanea el QR de la computadora.';

  @override
  String get syncLocked => 'Desbloquea SoloKey para sincronizar.';

  @override
  String get syncErrorGeneric => 'No se pudo sincronizar. Vuelve a intentarlo.';

  @override
  String get syncRetry => 'Volver a intentar';

  @override
  String get syncUnlockTitle => 'Desbloquear la computadora';

  @override
  String get syncUnlockDetail =>
      'Con tu huella, sin escribir la contraseña en la computadora';

  @override
  String get syncBiometricReason => 'Confirma para desbloquear tu computadora';

  @override
  String get syncUnlockSent =>
      'Listo, se envió. La computadora debería desbloquearse.';

  @override
  String get syncUnlockRelink =>
      'La computadora ya no reconoce este celular para desbloquearla. Quita el vínculo y vuelve a vincular con la computadora desbloqueada.';

  @override
  String get syncUnlockFailed =>
      'La computadora no se desbloqueó. Escribe la contraseña maestra en ella.';

  @override
  String get syncAuthCancelled => 'Se canceló la huella.';

  @override
  String get syncNoToken =>
      'Vuelve a vincular con la computadora desbloqueada para usar esto.';

  @override
  String get syncRemoteUnlockReceived =>
      'Un celular desbloqueó esta computadora.';

  @override
  String get syncClientConnecting => 'Un celular se está conectando…';

  @override
  String get syncLinkSection => 'Vínculo';

  @override
  String get syncRemoveLink => 'Quitar vínculo';

  @override
  String get syncRemoveLinkDetail =>
      'Los equipos dejan de sincronizarse. Tus datos se quedan.';

  @override
  String get syncRemoveConfirmTitle => '¿Quitar el vínculo?';

  @override
  String get syncRemoveConfirmMessage =>
      'Para volver a sincronizar habrá que vincular otra vez con el QR.';

  @override
  String get syncRemove => 'Quitar';

  @override
  String get auditIssueTooShortTitle => 'Contraseña demasiado corta';

  @override
  String get auditIssueTooShortDesc => 'Tiene menos de 8 caracteres.';

  @override
  String get auditIssueWeakTitle => 'Contraseña débil';

  @override
  String get auditIssueWeakLettersDesc =>
      'Solo letras, sin números ni símbolos.';

  @override
  String get auditIssueWeakNumbersDesc => 'Solo números.';

  @override
  String get auditIssueReusedTitle => 'Contraseña reutilizada';

  @override
  String get auditIssueReusedDesc =>
      'Esta contraseña está usada en múltiples cuentas.';

  @override
  String get auditIssueBreachedTitle => 'Contraseña filtrada';

  @override
  String auditIssueBreachedDesc(int count) {
    return 'Esta contraseña aparece en $count filtraciones de datos en internet. ¡Cámbiala de inmediato!';
  }

  @override
  String get auditIssueNoPasswordTitle => 'Sin contraseña guardada';

  @override
  String get auditIssueNoPasswordDesc =>
      'Esta credencial no tiene contraseña registrada.';

  @override
  String get auditIssueRotationTitle => 'Rotación requerida';

  @override
  String auditIssueRotationDesc(int days, int interval) {
    return 'Expiró hace $days días (establecido cada $interval días).';
  }

  @override
  String get auditIssueStaleTitle => 'Contraseña antigua';

  @override
  String auditIssueStaleDesc(int days) {
    return 'No se ha actualizado en más de 6 meses ($days días).';
  }

  @override
  String get notifRotationChannelName => 'Recordatorios de rotación';

  @override
  String get notifRotationChannelDesc =>
      'Alertas cuando una contraseña debe rotarse por seguridad.';

  @override
  String get notifRotationTitle => 'Rotación de contraseña requerida';

  @override
  String notifRotationBody(String title) {
    return 'Tu contraseña para \"$title\" ha expirado. Cámbiala ahora por seguridad.';
  }

  @override
  String notifRotationBodyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count contraseñas tocan cambiarse. Abre SoloKey para ver cuáles.',
      one: 'Una contraseña toca cambiarse. Abre SoloKey para ver cuál.',
    );
    return '$_temp0';
  }

  @override
  String get notifActionChangePassword => 'Cambiar contraseña';

  @override
  String get notifActionSnooze3d => 'Posponer 3 días';

  @override
  String get notifApprovalTitle => 'Aprobar inicio de sesión';

  @override
  String get notifApprovalBody =>
      'Tu computadora pide desbloquearse. Toca para aprobar.';

  @override
  String notifApprovalBodyNamed(String name) {
    return '¿Desbloquear \"$name\"? Toca para aprobar.';
  }

  @override
  String get notifSyncTitle => 'Bóveda sincronizada';

  @override
  String notifSyncBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count cambios sincronizados',
      one: '1 cambio sincronizado',
    );
    return '$_temp0';
  }

  @override
  String get v1CopyTitle => 'Quedó una copia de la versión anterior';

  @override
  String v1CopyBody(String path) {
    return 'Al actualizar, SoloKey guardó la bóveda de antes tal como estaba, en $path. Se abre con la contraseña maestra y el código de recuperación de ese día: si todo está en su lugar, bórrala.';
  }

  @override
  String get v1CopyHomeBody =>
      'Revísala en Ajustes y bórrala si ya no la necesitas.';

  @override
  String get v1CopySee => 'Ver en Ajustes';

  @override
  String get v1CopyDelete => 'Borrar la copia';

  @override
  String get v1CopyDeleteConfirmTitle =>
      '¿Borrar la copia de la versión anterior?';

  @override
  String get v1CopyDeleteConfirmMessage =>
      'No se puede deshacer. Tu bóveda de ahora no cambia.';

  @override
  String get v1CopyDeleted => 'Copia borrada';

  @override
  String get v1CopyDeleteFailed =>
      'No se pudo borrar la copia. Inténtalo de nuevo.';
}
