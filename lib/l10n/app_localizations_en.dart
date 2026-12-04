// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get authDefaultReason => 'Verify your identity to continue';

  @override
  String get authCancelled => 'Your identity was not verified';

  @override
  String get vaultFilterTotp => 'Authenticators';

  @override
  String get vaultFilterPasskeys => 'Passkeys';

  @override
  String get vaultFilterSsh => 'SSH keys';

  @override
  String get vaultFilterApiKeys => 'API keys';

  @override
  String get vaultFilterNotes => 'Notes';

  @override
  String get vaultFilterHidden => 'Hidden';

  @override
  String get vaultFilterFolder => 'Folder';

  @override
  String get vaultFiltersLabel => 'Vault filters';

  @override
  String vaultSortPill(String order) {
    return 'Order: $order';
  }

  @override
  String get vaultSortManualShort => 'manual';

  @override
  String get vaultSortTitleShort => 'A-Z';

  @override
  String get vaultSortRecentShort => 'recent';

  @override
  String get vaultSortSheetTitle => 'Sort the vault';

  @override
  String vaultReviewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count to review',
      one: '1 to review',
    );
    return '$_temp0';
  }

  @override
  String get vaultReviewOpen => 'Open Security';

  @override
  String get vaultPathLabel => 'Folder path';

  @override
  String get vaultManageFolder => 'Manage folder';

  @override
  String get vaultCopyUser => 'Copy username';

  @override
  String get vaultCopyPassword => 'Copy password';

  @override
  String get vaultCopyApiKey => 'Copy API key';

  @override
  String get vaultCopyPublicKey => 'Copy public key';

  @override
  String get vaultCopyAuthReason => 'Verify it\'s you to copy';

  @override
  String get vaultEmptyHint =>
      'Save passwords, codes and keys; everything stays encrypted on this device.';

  @override
  String get vaultEmptyAdd => 'Add the first one';

  @override
  String get vaultNoResultsHint => 'Try another search or clear the filters.';

  @override
  String get vaultClearFilters => 'Clear filters';

  @override
  String get vaultFolderEmpty => 'Nothing in this folder';

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonSave => 'Save';

  @override
  String get commonClose => 'Close';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonRetry => 'Retry';

  @override
  String get commonClear => 'Clear';

  @override
  String get commonExpand => 'Expand';

  @override
  String get commonCollapse => 'Collapse';

  @override
  String get commonShowPassword => 'Show password';

  @override
  String get commonHidePassword => 'Hide password';

  @override
  String get formDeleteField => 'Delete field';

  @override
  String get unlockSubtitle => 'Your vault is locked';

  @override
  String get unlockMasterPasswordHint => 'Master password';

  @override
  String get unlockButton => 'Unlock';

  @override
  String unlockLockedFor(String time) {
    return 'Locked ($time)';
  }

  @override
  String get unlockWifiAvailable => 'Approve from your phone';

  @override
  String get unlockForgotPassword => 'Forgot your master password?';

  @override
  String get unlockFromMobile => 'Unlocking from mobile device…';

  @override
  String unlockTooManyAttempts(String time) {
    return 'Too many attempts. Retry in $time.';
  }

  @override
  String get unlockLockoutRestarts =>
      'If you close SoloKey, the wait starts over.';

  @override
  String unlockRemoteFailed(String msg) {
    return 'Remote unlock failed: $msg';
  }

  @override
  String get unlockRemoteError => 'Remote unlock error';

  @override
  String get unlockBiometricReason => 'Unlock your vault';

  @override
  String get unlockWrongPassword => 'Incorrect master password';

  @override
  String unlockWrongPasswordLocked(String time) {
    return 'Incorrect password. Locked for $time.';
  }

  @override
  String get unlockVaultWiped => 'Vault wiped after too many failed attempts.';

  @override
  String get unlockBiometricFailed =>
      'Biometric authentication failed or not configured.';

  @override
  String get unlockGenericError => 'Could not unlock the vault.';

  @override
  String get unlockMigrating => 'Updating your vault';

  @override
  String get unlockMigrationFailed =>
      'Couldn\'t update it; your previous vault is still intact.';

  @override
  String get recoveryUpdateTitle => 'Your vault was updated';

  @override
  String get recoveryUpdateBody =>
      'Your old recovery code no longer works. Save this new one: it is the only way back in if you forget your master password.';

  @override
  String get recoveryPracticeTitle => 'Do you still have your recovery code?';

  @override
  String get recoveryPracticeBody =>
      'Every three months we ask you to type it, without showing it, to check you still have it at hand. It is the only way back in if you forget your master password.';

  @override
  String get recoveryPracticeCheck => 'Check';

  @override
  String get recoveryPracticeLater => 'Not now';

  @override
  String get recoveryPracticeWrong => 'It does not match';

  @override
  String get recoveryPracticeWrongBody =>
      'Check where you saved it and try again. If you no longer have it, make a new one: the old one will stop working.';

  @override
  String get recoveryPracticeNewCode => 'Make a new one';

  @override
  String get recoveryPracticeNewTitle => 'Your new code';

  @override
  String get recoveryPracticeNewBody =>
      'The old one no longer works. Save this one: it is the only way back in if you forget your master password.';

  @override
  String get recoveryPracticeOk =>
      'Your code works. We will ask again in three months.';

  @override
  String get unlockWithWindowsHello => 'Unlock with Windows Hello';

  @override
  String get unlockWithBiometrics => 'Unlock with biometrics';

  @override
  String get unlockOrUseMasterPassword => 'or type your master password';

  @override
  String unlockAttemptsBeforeLockout(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attempts left before a temporary lock',
      one: '1 attempt left before a temporary lock',
    );
    return '$_temp0';
  }

  @override
  String unlockAttemptsBeforeWipe(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attempts left before the vault is wiped',
      one: '1 attempt left before the vault is wiped',
    );
    return '$_temp0';
  }

  @override
  String get settingsSectionAppearance => 'Appearance';

  @override
  String get settingsSectionLanguage => 'Language';

  @override
  String get settingsSectionQuickFill => 'Quick-Fill';

  @override
  String get settingsAutoLockLabel => 'Auto-lock';

  @override
  String settingsAutoLockValue(int minutes) {
    return '$minutes min';
  }

  @override
  String get settingsClearClipboardLabel => 'Clear what you copy';

  @override
  String settingsClearClipboardValue(int seconds) {
    return '$seconds s';
  }

  @override
  String get settingsBiometricLabel => 'Unlock with fingerprint or face';

  @override
  String get settingsBiometricSubtitle => 'The master password still works';

  @override
  String get settingsBiometricUnavailable =>
      'Not turned on: this phone has no fingerprint or screen lock. Set them up in the system settings and try again.';

  @override
  String get settingsHelloUnavailable =>
      'Not turned on: Windows Hello is not set up. Set it up in Windows Settings and try again.';

  @override
  String get settingsBiometricFailed => 'Not turned on. Try again.';

  @override
  String get settingsObscureLabel => 'Hide when switching apps';

  @override
  String get settingsObscureSubtitle =>
      'Recent apps and screenshots don\'t show your data';

  @override
  String get settingsAutostartLabel => 'Start with Windows';

  @override
  String get settingsAutostartSubtitle => 'Starts minimized in the tray';

  @override
  String get settingsQuickFillDescription =>
      'With the shortcut, from any app: search and copy username or password';

  @override
  String get commonDisabled => 'Disabled';

  @override
  String get settingsSectionAbout => 'About';

  @override
  String get settingsSectionDanger => 'Danger zone';

  @override
  String get settingsThemeTitle => 'Theme';

  @override
  String get settingsDensityTitle => 'Density';

  @override
  String get densityComfortable => 'Comfortable';

  @override
  String get densityCompact => 'Compact';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get settingsWipeTitle => 'Erase the vault after failed attempts';

  @override
  String get settingsWipeSubtitle =>
      'If someone tries many passwords, everything is erased. It can\'t be undone.';

  @override
  String get settingsSyncComputerTitle => 'Sync';

  @override
  String get settingsSyncComputerSubtitle =>
      'Your phone and your computer, on the same network';

  @override
  String get settingsAutofillTitle => 'Autofill in other apps';

  @override
  String get settingsAutofillSubtitle =>
      'SoloKey fills username and password in apps and the browser';

  @override
  String get settingsBackupTitle => 'Automatic backup';

  @override
  String get settingsBackupDaily => 'Daily';

  @override
  String get settingsBackupWeekly => 'Weekly';

  @override
  String get settingsBackupMonthly => 'Monthly';

  @override
  String settingsBackupEveryNDays(int days) {
    return 'Every $days days';
  }

  @override
  String get settingsBackupFrequency => 'How often';

  @override
  String get settingsBackupChooseFolder => 'Choose folder';

  @override
  String get settingsBackupPassword => 'Backup password';

  @override
  String get settingsBackupPasswordKeep =>
      'Backup password (leave empty to keep it)';

  @override
  String get settingsLockNowTitle => 'Lock now';

  @override
  String get settingsLockNowSubtitle => 'Closes the vault right away';

  @override
  String get settingsVersionLabel => 'Version';

  @override
  String get settingsAboutTagline => 'Your passwords, only on your devices';

  @override
  String get settingsSectionShortcuts => 'Keyboard shortcuts';

  @override
  String get settingsGroupAccess => 'Access and lock';

  @override
  String get settingsGroupData => 'Your data';

  @override
  String get settingsGroupDevices => 'Between devices';

  @override
  String get settingsGroupAndroid => 'On Android';

  @override
  String get settingsGroupWindows => 'On Windows';

  @override
  String get settingsHelloLabel => 'Unlock with Windows Hello';

  @override
  String get settingsAutoLockDetail => 'After that long without using the app';

  @override
  String get settingsClearClipboardDetail =>
      'What you copy is cleared on its own after that long';

  @override
  String settingsBackupFolder(String name) {
    return 'In the folder $name';
  }

  @override
  String get settingsBackupNoFolderYet => 'Choose a folder first';

  @override
  String get settingsBackupChangeFolder => 'Change folder';

  @override
  String get settingsBackupNeedsAll =>
      'To turn it on, choose the folder and a password.';

  @override
  String get settingsPasskeysNote =>
      'Passkeys are kept as a backup: find them in the vault with the type filter.';

  @override
  String settingsWipeValue(int count) {
    return 'After $count attempts';
  }

  @override
  String settingsWipeConfirmTitle(int count) {
    return 'Erase after $count attempts?';
  }

  @override
  String settingsWipeConfirmMessage(int count) {
    return 'If the master password is typed wrong $count times in a row, this device\'s vault is erased and can\'t be recovered. Keep your backup up to date.';
  }

  @override
  String get settingsWipeConfirm => 'Turn on';

  @override
  String get shortcutCommandPalette => 'Command palette';

  @override
  String get shortcutNewCredential => 'New credential';

  @override
  String get shortcutEditCredential => 'Edit selected';

  @override
  String get shortcutLock => 'Lock vault';

  @override
  String get shortcutReset => 'Reset to defaults';

  @override
  String get shortcutEditTitle => 'Set shortcut';

  @override
  String get shortcutCapturePrompt => 'Press the key combination…';

  @override
  String get shortcutNeedsModifier => 'Add a modifier (Ctrl, Alt or Shift)';

  @override
  String get shortcutConflict =>
      'That combination is already used by another shortcut';

  @override
  String get shortcutCopyUsername => 'Copy username';

  @override
  String get shortcutCopyPassword => 'Copy password';

  @override
  String get shortcutSearch => 'Search the vault';

  @override
  String get shortcutHelp => 'Show the shortcuts';

  @override
  String get shortcutsSheetTitle => 'Keyboard shortcuts';

  @override
  String get shortcutsListMove => 'Move through the list';

  @override
  String get shortcutsCloseDetail => 'Close the detail';

  @override
  String get shortcutsQuickFill => 'Quick-Fill from any app';

  @override
  String get shortcutsBringFront => 'Bring SoloKey to the front from any app';

  @override
  String get shortcutsChange => 'Change shortcuts';

  @override
  String get commandSearchHint => 'Search a credential or an action';

  @override
  String get syncNavError => 'Failed';

  @override
  String get desktopPickCredential => 'Pick a credential';

  @override
  String get desktopPickCredentialHint =>
      'Use ↑ ↓ to move through the list and Ctrl + / to see every shortcut.';

  @override
  String get desktopSidebarFold => 'Fold the sidebar';

  @override
  String get desktopSidebarUnfold => 'Open the sidebar';

  @override
  String get languageSystem => 'Follow system';

  @override
  String get languageSpanish => 'Spanish';

  @override
  String get languageEnglish => 'English';

  @override
  String get splashTagline => 'Your secure vault';

  @override
  String get setupSubtitle =>
      'It\'s the key to your vault. Pick one you\'ll remember: in the next step you get a code in case you ever forget it.';

  @override
  String get setupV1ConfigLost =>
      'The settings from the previous version could not be read. Create a new vault and import the backup you exported from 1.x.';

  @override
  String get setupMinChars => 'At least 12 characters';

  @override
  String get setupConfirmLabel => 'Confirm password';

  @override
  String get setupPasswordsMismatch => 'Passwords do not match';

  @override
  String get setupCreateButton => 'Create vault';

  @override
  String get setupNeedUppercase => 'Include at least one uppercase letter';

  @override
  String get setupNeedNumber => 'Include at least one number';

  @override
  String get setupNeedSymbol => 'Include at least one symbol';

  @override
  String get setupReqChars => '12+ characters';

  @override
  String get setupReqUppercase => 'Uppercase';

  @override
  String get setupReqNumber => 'Number';

  @override
  String get setupReqSymbol => 'Symbol';

  @override
  String get commonCreate => 'Create';

  @override
  String get navAudit => 'Audit';

  @override
  String get navSettings => 'Settings';

  @override
  String get navCredentials => 'Credentials';

  @override
  String get navFolders => 'Folders';

  @override
  String get navFavorites => 'Favorites';

  @override
  String get navVault => 'Vault';

  @override
  String get navSecurity => 'Security';

  @override
  String get filterAll => 'All';

  @override
  String get filterPasswords => 'Passwords';

  @override
  String get securityHubSubtitle => 'Tools to keep your vault healthy';

  @override
  String get securityHubAuditDesc => 'Weak, reused and breached passwords';

  @override
  String get securityHubGenerator => 'Password generator';

  @override
  String get securityHubGeneratorDesc => 'Create strong, unique passwords';

  @override
  String get securityHubSecureFilesDesc => 'Encrypted documents and images';

  @override
  String get securityHubSyncDesc => 'Pair this device over your network';

  @override
  String get securityHubRecoveryDesc => 'Reset your master password';

  @override
  String get generatorSheetTitle => 'Generate password';

  @override
  String get commandNoResults => 'No results';

  @override
  String get commandActionsGroup => 'Actions';

  @override
  String get commandCredentialsGroup => 'Credentials';

  @override
  String get commandHintNavigate => 'Navigate';

  @override
  String get commandHintSelect => 'Open';

  @override
  String get commandHintClose => 'Close';

  @override
  String get detailTotpSecret => 'Secret key';

  @override
  String get detailCopyCode => 'Copy code';

  @override
  String get healthReused => 'Reused';

  @override
  String get auditScoreTitle => 'Vault health';

  @override
  String auditScoreIssues(int count) {
    return '$count issues to review';
  }

  @override
  String get homeSearchHint => 'Search credentials…';

  @override
  String get homeLockTooltip => 'Lock';

  @override
  String get homeFabNew => 'New';

  @override
  String homeLoadError(String msg) {
    return 'Error: $msg';
  }

  @override
  String get homeEmptyVault => 'Your vault is empty';

  @override
  String get sortManual => 'Manual order';

  @override
  String get sortTitleAsc => 'Name (A–Z)';

  @override
  String get sortUpdatedDesc => 'Recently updated';

  @override
  String get homeReorderStart => 'Reorder';

  @override
  String get homeReorderDone => 'Done';

  @override
  String get homeReorderHint => 'Drag the handle to reorder';

  @override
  String get folderDialogTitle => 'Folder';

  @override
  String get folderNameLabel => 'Folder name';

  @override
  String get folderNameHint => 'e.g. Work, Social…';

  @override
  String get commonAccept => 'Accept';

  @override
  String commonErrorDetail(String msg) {
    return 'Error: $msg';
  }

  @override
  String get detailNotFound => 'Credential not found';

  @override
  String get detailRemoveFavorite => 'Remove from favorites';

  @override
  String get detailAddFavorite => 'Add to favorites';

  @override
  String get detailViewHistory => 'View password history';

  @override
  String get detailDeleteTitle => 'Delete credential';

  @override
  String detailDeleteBody(String title) {
    return 'Delete \"$title\"? This action cannot be undone.';
  }

  @override
  String get detailDeleteAuthReason => 'Verify to delete this credential';

  @override
  String get detailRevealAuthReason => 'Authenticate to reveal this secret';

  @override
  String get detailRevealSecret => 'Reveal secret';

  @override
  String get detailHideSecret => 'Hide secret';

  @override
  String detailCopyField(String field) {
    return 'Copy $field';
  }

  @override
  String detailHideCountdown(int seconds) {
    return 'Auto-hides in ${seconds}s';
  }

  @override
  String get detailOpenSite => 'Open site';

  @override
  String get detailOpenSiteError => 'Could not open the site';

  @override
  String get detailPasskeyHandleNote =>
      'The private key handle stays encrypted in your vault.';

  @override
  String get detailTotpExportQr => 'Export as QR';

  @override
  String get detailTotpExportQrAuthReason =>
      'Confirm it\'s you to show the authenticator QR';

  @override
  String get detailTotpExportQrTitle => 'Scan on another device';

  @override
  String get detailTotpExportQrWarning =>
      'Anyone who scans this can generate your codes. Keep it private.';

  @override
  String get fieldUsername => 'Username';

  @override
  String get fieldPassword => 'Password';

  @override
  String get fieldWebsite => 'Website';

  @override
  String get fieldNotes => 'Notes';

  @override
  String get fieldKeyType => 'Key type';

  @override
  String get fieldPrivateKey => 'Private key';

  @override
  String get fieldPublicKey => 'Public key';

  @override
  String get fieldKeyPassphrase => 'Key passphrase';

  @override
  String get typePassword => 'Password';

  @override
  String get typeApiKey => 'API key';

  @override
  String get typeSecureNote => 'Secure note';

  @override
  String get typeTotp => 'Authenticator (2FA)';

  @override
  String get typePasskey => 'Passkey backup';

  @override
  String get typeSshKey => 'SSH key';

  @override
  String get rotationMonthly => 'Monthly';

  @override
  String get rotationQuarterly => 'Every 3 months';

  @override
  String get rotationSemiAnnually => 'Every 6 months';

  @override
  String rotationCustom(int days) {
    return 'Custom ($days days)';
  }

  @override
  String get rotationOverdueTitle => 'Time to change this password';

  @override
  String get rotationReminderTitle => 'Change reminder';

  @override
  String rotationOverdueBody(int days) {
    return 'You should change this password. More than $days days have passed since the last update.';
  }

  @override
  String rotationReminderBody(int days, String interval) {
    return 'Next change required in $days days ($interval).';
  }

  @override
  String get secretDecrypting => 'Decrypting…';

  @override
  String get secretDecryptAuthReason => 'Authenticate to decrypt this secret';

  @override
  String secretDecryptError(String msg) {
    return 'Decryption error: $msg';
  }

  @override
  String get pinDialogTitle => 'Enter secondary PIN';

  @override
  String get pinDialogLabel => 'Secondary PIN';

  @override
  String get totpTitle => 'Verification code (2FA)';

  @override
  String get totpClipboardLabel => 'Verification code';

  @override
  String get totpInvalid => 'Invalid';

  @override
  String get a11yFavorite => 'Favorite';

  @override
  String get a11yDoubleEncrypted => 'Double-encrypted';

  @override
  String get historyTitle => 'History';

  @override
  String get historyEmpty => 'No old passwords.';

  @override
  String get historyCopyTooltip => 'Copy password';

  @override
  String get historyClipboardLabel => 'Historical password';

  @override
  String get historyRestoreTooltip => 'Restore password';

  @override
  String get historyRestoreTitle => 'Restore password?';

  @override
  String get historyRestoreBody =>
      'This will replace the credential\'s current password with this historical one. Continue?';

  @override
  String get historyRestoreConfirm => 'Restore';

  @override
  String get historyRestoreSuccess => 'Password restored successfully';

  @override
  String historyRestoreError(String msg) {
    return 'Error restoring the password: $msg';
  }

  @override
  String get recoveryTitle => 'Recover access';

  @override
  String get recoveryCodeTitle => 'Recovery code';

  @override
  String get recoveryCodeDescription =>
      'Type the code you saved when you created your vault. With it you choose a new master password.';

  @override
  String get recoveryEnterCode => 'Enter the recovery code';

  @override
  String get recoveryWrongCode => 'Incorrect code. Check it and try again.';

  @override
  String get recoveryVerifyButton => 'Verify code';

  @override
  String get recoveryEnterNewPassword => 'Enter the new master password';

  @override
  String get recoveryMin8 => 'The password must be at least 8 characters';

  @override
  String get recoveryPasswordUpdated => 'Master password updated successfully';

  @override
  String get recoveryCodeVerified =>
      'Code verified. Now set your new master password.';

  @override
  String get recoveryNewPasswordLabel => 'New master password';

  @override
  String get recoveryResetButton => 'Reset master password';

  @override
  String get recoveryCodeWarning =>
      'It\'s shown only this once. Keep it off this device, on paper for example.';

  @override
  String get recoveryCopyCode => 'Copy code';

  @override
  String get singleCopyTitle => 'Don\'t let SoloKey be your only copy';

  @override
  String get singleCopyBody =>
      'SoloKey hasn\'t passed an external audit yet. Keep a separate copy, on paper for example, of what you can\'t lose: your recovery code, your 2FA seeds and your accounts\' recovery keys.';

  @override
  String accessStepOf(int current, int total) {
    return 'Step $current of $total';
  }

  @override
  String get recoveryStepEnterCode => 'Enter your recovery code';

  @override
  String get recoveryStepNewPassword => 'Set a new master password';

  @override
  String get setupStepCreate => 'Create your master password';

  @override
  String get setupStepSaveCode => 'Save your recovery code';

  @override
  String get setupStepImport => 'Bring your passwords';

  @override
  String get setupCodeIntro =>
      'If you forget your master password, this code is the only way back in.';

  @override
  String setupCodeConfirmLabel(int group) {
    return 'Type group $group of the code';
  }

  @override
  String get setupCodeConfirmHelp => 'So we know you saved it right.';

  @override
  String setupCodeConfirmWrong(int group) {
    return 'It doesn\'t match group $group. Check the code.';
  }

  @override
  String get setupCodeConfirmButton => 'Confirm and continue';

  @override
  String get setupImportBody =>
      'Were you using another password manager? Bring your passwords now or later from Settings.';

  @override
  String get setupImportButton => 'Import passwords';

  @override
  String get setupImportDone => 'Go to my vault';

  @override
  String get unlockUseSecureKeyboard => 'Use the secure keyboard';

  @override
  String get autofillOnboardingTitle => 'Autofill';

  @override
  String get autofillActiveTitle => 'SoloKey is active!';

  @override
  String get autofillEnableTitle => 'Enable autofill';

  @override
  String get autofillActiveDesc =>
      'SoloKey will automatically fill your passwords in any app or browser on your device.';

  @override
  String get autofillEnableDesc =>
      'Let SoloKey fill your passwords automatically in apps and browsers.';

  @override
  String get autofillOpenSettings => 'Open Autofill settings';

  @override
  String get autofillVerifyStatus => 'I enabled it, check status';

  @override
  String get autofillFeatureDetection => 'Finds sign-in forms on its own';

  @override
  String get autofillFeatureBiometric =>
      'Asks for your fingerprint before filling (biometrics)';

  @override
  String get autofillFeatureNeverExposed =>
      'Credentials never exposed to the OS';

  @override
  String get autofillStatusActive => 'Active';

  @override
  String get autofillStatusInactive => 'Inactive';

  @override
  String get autofillStep1Title => 'Tap \"Open Autofill settings\"';

  @override
  String get autofillStep1Sub => 'The system settings will open';

  @override
  String get autofillStep2Title => 'Select \"SoloKey\" as the provider';

  @override
  String get autofillStep2Sub => 'Find SoloKey in the list of apps';

  @override
  String get autofillStep3Title => 'Confirm and return to the app';

  @override
  String get autofillStep3Sub => 'Autofill will be enabled';

  @override
  String get quickFillTitle => 'Quick-Fill';

  @override
  String get quickFillSearchHint => 'Search a credential';

  @override
  String get quickFillCopyPassword => 'Copy password';

  @override
  String get commonGotIt => 'Got it';

  @override
  String get auditTitle => 'Security Audit';

  @override
  String get auditAnalysisTitle => 'Security Analysis';

  @override
  String get auditAnalysisDesc =>
      'SoloKey analyses your credentials locally to identify weak, short, reused or old passwords.';

  @override
  String get auditBreachCheck => 'Check breaches (online)';

  @override
  String get auditPrivateBadge => 'PRIVATE';

  @override
  String get auditBreachDesc =>
      'Checks HaveIBeenPwned for your passwords in known leaks, without ever sending your password.';

  @override
  String get auditAllGoodTitle => 'All good!';

  @override
  String get auditAllGoodDesc => 'No problems were found in your vault.';

  @override
  String get auditSeverityCritical => 'Critical';

  @override
  String get auditSeverityWarning => 'Warning';

  @override
  String get auditSeverityInfo => 'Info';

  @override
  String get passkeyDomain => 'Domain (RP ID)';

  @override
  String get passkeyService => 'Service';

  @override
  String get passkeyVerification => 'Verification';

  @override
  String get passkeyVerificationRequired => 'Required (Biometric / PIN)';

  @override
  String get passkeyVerificationOptional => 'Optional';

  @override
  String get passkeyCredentialId => 'Credential ID';

  @override
  String get passkeyCredentialIdCopied => 'Credential ID copied';

  @override
  String get passkeyIconLabel => 'Passkey';

  @override
  String get passkeyRegistered => 'Registered';

  @override
  String get passkeyPrivateKeyNote =>
      'The private key never leaves the device. Only the identifying information is stored.';

  @override
  String get formNewTitle => 'New credential';

  @override
  String get formEditTitle => 'Edit credential';

  @override
  String get formCreated => 'Credential created';

  @override
  String get formSaved => 'Changes saved';

  @override
  String get formSaveChanges => 'Save changes';

  @override
  String get formCreateCredential => 'Create credential';

  @override
  String get formFieldRequired => 'Required field';

  @override
  String get formErrPinRequiredEnable =>
      'You must enter a secondary PIN for double encryption';

  @override
  String get formErrPinRequiredDisable =>
      'Enter the secondary PIN to disable double encryption';

  @override
  String get formQrNotTotp => 'The QR code isn\'t from an authenticator.';

  @override
  String get formQrScanned => 'QR code scanned successfully';

  @override
  String get formQrNoSecret => 'No secret key was found in the QR.';

  @override
  String get formQrReadError => 'Error reading the QR code.';

  @override
  String get formSshGenerated => 'SSH keys generated (Ed25519)';

  @override
  String get formSshGenError => 'Error generating the SSH key.';

  @override
  String get formCustomFieldsTitle => 'Custom fields';

  @override
  String get formNoCustomFields => 'No custom fields.';

  @override
  String get formAddField => 'Add field';

  @override
  String get formEditField => 'Edit field';

  @override
  String get formNewCustomField => 'New custom field';

  @override
  String get formFieldNameLabel => 'Field name';

  @override
  String get formFieldNameHint => 'e.g. PIN, Security question';

  @override
  String get formNameRequired => 'Name required';

  @override
  String get formFieldValueLabel => 'Field value';

  @override
  String get formFieldValueHint => 'e.g. 1234, Home town';

  @override
  String get formValueRequired => 'Value required';

  @override
  String get formSecretField => 'Secret field';

  @override
  String get formSecretBadge => 'SECRET';

  @override
  String get formSecretFieldSub => 'Hides the value by default in the details.';

  @override
  String get formAdd => 'Add';

  @override
  String get formSectionIdentification => 'Identification';

  @override
  String get formTitleLabel => 'Title';

  @override
  String get formSectionContent => 'Content';

  @override
  String get formSectionNotes => 'Notes';

  @override
  String get formSecureContentLabel => 'Secure content';

  @override
  String get formNotesLabel => 'Additional notes';

  @override
  String get formSecureContentHint => 'Write your private note here…';

  @override
  String get formNotesHint => 'Optional — add context or reminders';

  @override
  String get formContentRequired => 'Content is required';

  @override
  String get formSectionOrganization => 'Organization';

  @override
  String get formFolderLabel => 'Folder';

  @override
  String get formMainVault => 'Main vault';

  @override
  String get formHintPassword => 'e.g. Netflix, GitHub, Gmail';

  @override
  String get formHintApiKey => 'e.g. OpenAI, Stripe, AWS';

  @override
  String get formHintSecureNote => 'e.g. Server keys, recovery phrase';

  @override
  String get formHintTotp => 'e.g. GitHub 2FA, Google';

  @override
  String get formHintPasskey => 'e.g. google.com Passkey';

  @override
  String get formHintSshKey => 'e.g. Production server, GitHub';

  @override
  String get formSectionLogin => 'Login credentials';

  @override
  String get formUserEmailLabel => 'Username / Email';

  @override
  String get formUserEmailHint => 'user@example.com';

  @override
  String get formWebsiteLabel => 'Website / URL';

  @override
  String get formWebsiteHint => 'https://example.com';

  @override
  String get formSectionApi => 'API details';

  @override
  String get formServiceNameLabel => 'Service name';

  @override
  String get formServiceNameHint => 'e.g. OpenAI, Stripe, Supabase';

  @override
  String get formApiKeyLabel => 'API key';

  @override
  String get formEndpointLabel => 'Service address (URL)';

  @override
  String get formScopesLabel => 'Permissions / Scopes';

  @override
  String get formSection2fa => '2FA setup';

  @override
  String get formTotpDesc =>
      'Enter the secret key the website gives you when you turn on two-step verification, or scan its QR code.';

  @override
  String get formScanQr => 'Scan QR code';

  @override
  String get formScanQrScreen => 'Scan QR from screen';

  @override
  String get formQrScreenNoQr => 'No QR code was found in the capture.';

  @override
  String get formQrScreenError => 'Couldn\'t capture the screen.';

  @override
  String get formOrManually => 'or enter manually';

  @override
  String get formAccountIssuerLabel => 'Account / Issuer';

  @override
  String get formAccountIssuerHint => 'e.g. GitHub, Google, AWS';

  @override
  String get formTotpSecretLabel => 'Secret key';

  @override
  String get formSectionPasskey => 'Passkey';

  @override
  String get formPasskeyDesc =>
      'Passkeys are created on each website, from your phone or your computer.';

  @override
  String get formPasskeyHint =>
      'SoloKey keeps an encrypted backup of its details here.';

  @override
  String get formSectionSsh => 'SSH key';

  @override
  String get formGenerateSsh => 'Generate SSH keys (Ed25519)';

  @override
  String get formPrivateKeyRequired => 'The private key is required';

  @override
  String get formPublicKeyOptional => 'Public key (Optional)';

  @override
  String get formKeyPassphraseOptional => 'Key passphrase (Optional)';

  @override
  String get formSectionDoubleEnc => 'Double encryption';

  @override
  String get formEnableDoubleEnc => 'Turn on double encryption';

  @override
  String get formDoubleEncDesc =>
      'Asks for an extra PIN to see this entry\'s secrets.';

  @override
  String get formPinSecondaryEditLabel =>
      'Secondary PIN (leave empty to keep it)';

  @override
  String get formPinSecondaryLabel => 'Secondary PIN';

  @override
  String get formPinSecondaryRequired => 'The secondary PIN is required';

  @override
  String get formBiometricUnlock => 'Unlock with fingerprint or face';

  @override
  String get formBiometricUnlockSub =>
      'Keeps the PIN encrypted so you can open it fast with your fingerprint or face.';

  @override
  String get formSectionRotation => 'Rotation reminder';

  @override
  String get formRotationLabel => 'Remind to change password';

  @override
  String get formRotNone => 'Don\'t remind';

  @override
  String get formRotMonthly => 'Every month';

  @override
  String get formRotCustom => 'Custom (days)';

  @override
  String get formCustomDaysLabel => 'Days to remind';

  @override
  String get formCustomDaysRequired => 'You must enter the number of days';

  @override
  String get formCustomDaysInvalid => 'Enter a valid number of days';

  @override
  String get formDiscardTitle => 'Discard changes?';

  @override
  String get formDiscardMessage =>
      'You have unsaved changes. If you leave now they will be lost.';

  @override
  String get formDiscardKeep => 'Keep editing';

  @override
  String get formDiscardLeave => 'Discard';

  @override
  String get formErrInvalidUrl => 'Enter a valid web address';

  @override
  String get formErrInvalidTotp =>
      'Invalid secret key: only letters A to Z and numbers 2 to 7';

  @override
  String get formPasteTotp => 'Paste authenticator link';

  @override
  String get formPasteApplied => 'Authenticator filled from the clipboard';

  @override
  String get formPasteNoOtpauth =>
      'The clipboard has no authenticator link (otpauth://)';

  @override
  String get formGenerate => 'Generate';

  @override
  String get formGenerateTooltip => 'Generate a password';

  @override
  String get formTypeLabel => 'Type';

  @override
  String get formFavorite => 'Favorite';

  @override
  String get formMoreOptions => 'More options';

  @override
  String get formMoreOptionsHint =>
      'Your own fields, extra PIN and change reminder';

  @override
  String get formMoreOptionsHintNoRotation => 'Your own fields and extra PIN';

  @override
  String get formPinDigitsOnly => 'Numbers only';

  @override
  String get qrScanHint => 'Point the camera at the QR code';

  @override
  String get qrScanInvalid => 'This QR code doesn\'t work here';

  @override
  String get folderDeleteKeepsItems => 'What\'s inside isn\'t deleted';

  @override
  String folderDeleteMoveTo(String name) {
    return 'Move what\'s inside to \"$name\"';
  }

  @override
  String get vaultPickFolderTitle => 'Show a folder';

  @override
  String get vaultPickFolderAll => 'Whole vault';

  @override
  String vaultMoveTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Move $count to a folder',
      one: 'Move to a folder',
    );
    return '$_temp0';
  }

  @override
  String vaultMovedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Moved $count to the folder',
      one: 'Moved to the folder',
    );
    return '$_temp0';
  }

  @override
  String get vaultSelect => 'Select';

  @override
  String vaultSelectedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected',
      one: '1 selected',
      zero: 'None selected',
    );
    return '$_temp0';
  }

  @override
  String get vaultSelectAll => 'Select all';

  @override
  String get sidebarFoldersEmpty => 'No folders yet';

  @override
  String securityScoreLabel(int score) {
    return 'Score $score out of 100';
  }

  @override
  String get securityGroupBreached => 'Compromised';

  @override
  String get securityGroupWeak => 'Weak';

  @override
  String get securityGroupReused => 'Reused';

  @override
  String get securityGroupRotation => 'Due for a change';

  @override
  String get securityGroupSound => 'Healthy';

  @override
  String get securityGroupEmpty => 'Nothing in this group';

  @override
  String get securityShowAll => 'Show all';

  @override
  String securityVerdictBreached(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Change the $count compromised ones first',
      one: 'Change the compromised one first',
    );
    return '$_temp0';
  }

  @override
  String securityVerdictWeak(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Strengthen the $count weak passwords',
      one: 'Strengthen the weak password',
    );
    return '$_temp0';
  }

  @override
  String securityVerdictReused(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count passwords are shared between accounts',
      one: 'One password is used in another account',
    );
    return '$_temp0';
  }

  @override
  String securityVerdictRotation(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count passwords are due for a change',
      one: 'One password is due for a change',
    );
    return '$_temp0';
  }

  @override
  String get securityVerdictAllGood => 'All in order';

  @override
  String get securityCheckedOffline =>
      'Checked on this device, without looking for online breaches';

  @override
  String get securityCheckedOnline =>
      'Checked on this device and against known breaches';

  @override
  String securityReasonBreached(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'In $count breaches',
      one: 'In one breach',
    );
    return '$_temp0';
  }

  @override
  String get securityReasonShort => 'Too short';

  @override
  String get securityReasonNoPassword => 'No password';

  @override
  String securityReasonRotation(num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Overdue by $days days',
      one: 'Overdue by 1 day',
      zero: 'Due today',
    );
    return '$_temp0';
  }

  @override
  String securityReasonStale(num days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Unchanged for $days days',
    );
    return '$_temp0';
  }

  @override
  String get securityOnlineTitle => 'Online breaches';

  @override
  String get securityOnlineToggle => 'Look for online breaches';

  @override
  String get securityOnlineDetail =>
      'Asks Have I Been Pwned whether your passwords showed up in a breach';

  @override
  String get securityOnlineFootnote =>
      'Only the start of each password\'s fingerprint (hash) leaves, never the password. Off, nothing leaves the device.';

  @override
  String get securityToolsTitle => 'Tools';

  @override
  String get securityGeneratorCopy => 'Copy';

  @override
  String get formDupTitle => 'Possible duplicate';

  @override
  String formDupMessage(String title) {
    return '\"$title\" already uses this username. Save anyway?';
  }

  @override
  String get formDupReview => 'Review';

  @override
  String get formDupSaveAnyway => 'Save anyway';

  @override
  String get commonLoading => 'Loading…';

  @override
  String get folderNewSubfolder => 'New subfolder';

  @override
  String get folderDeleteTitle => 'Delete folder';

  @override
  String folderDeleteKeepBody(String name) {
    return '\"$name\" is removed. Its subfolders and credentials aren\'t deleted: choose where they go.';
  }

  @override
  String get folderDeleteMoveToParent => 'Move contents to parent folder';

  @override
  String get folderDeleteMoveToVault => 'Move what\'s inside to the vault';

  @override
  String get folderDeleted => 'Folder removed';

  @override
  String get folderRename => 'Rename';

  @override
  String get folderRenameTitle => 'Rename folder';

  @override
  String get folderNewNameLabel => 'New name';

  @override
  String get folderCreateSubfolder => 'Create subfolder';

  @override
  String get folderEmptyTitle => 'Empty folder';

  @override
  String get folderEmptyDesc => 'There are no subfolders or credentials here.';

  @override
  String get folderNew => 'New folder';

  @override
  String get folderAddSubfolder => 'Add subfolder';

  @override
  String folderItemCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items',
      one: '1 item',
      zero: 'No items',
    );
    return '$_temp0';
  }

  @override
  String get folderColorTitle => 'Color';

  @override
  String get folderEditTitle => 'Edit folder';

  @override
  String get folderTreeHint =>
      'Use the arrow keys to browse folders; press the menu button for actions.';

  @override
  String get folderSelectTitle => 'Select folder';

  @override
  String get folderNewRootShort => 'New root';

  @override
  String get folderNoneMainVault => 'None (Main vault)';

  @override
  String get favoriteToggleLabel => 'Mark as favorite';

  @override
  String get commonEdit => 'Edit';

  @override
  String get cardCopyUser => 'Copy username';

  @override
  String get cardCopyPassword => 'Copy password';

  @override
  String get cardCopyPasswordAuthReason => 'Authenticate to copy the password';

  @override
  String get cardMoveToFolder => 'Move to folder';

  @override
  String get cardNoFolder => 'No folder';

  @override
  String get cardMovedSuccess => 'Credential moved successfully';

  @override
  String get typeSelNote => 'Note';

  @override
  String get typeSelTotp => 'Authenticator';

  @override
  String get typeSelPasskey => 'Passkey';

  @override
  String get genRegenerate => 'Regenerate';

  @override
  String get genLengthLabel => 'Length';

  @override
  String get genLengthHint => 'Slide from 8 to 64 or type up to 256';

  @override
  String get genGeneratedPassword => 'Generated password';

  @override
  String get genUseAndCopy => 'Use & copy';

  @override
  String get strengthWeak => 'Weak';

  @override
  String get strengthFair => 'Fair';

  @override
  String get strengthGood => 'Good';

  @override
  String get strengthStrong => 'Strong';

  @override
  String clipboardCopiedClears(String label, int seconds) {
    return '$label copied · clears in ${seconds}s';
  }

  @override
  String get passwordRowGeneratorTooltip => 'Key generator';

  @override
  String get keyboardSpace => 'Space';

  @override
  String get settingsBackupCreateTitle => 'Create backup';

  @override
  String get settingsBackupCreateSubtitle =>
      'An encrypted copy of your vault in a file';

  @override
  String get settingsImportTitle => 'Import';

  @override
  String get settingsImportSubtitle => 'From a SoloKey backup or another app';

  @override
  String get backupWhatTitle => 'What goes in the backup?';

  @override
  String get backupWhatSubtitle => 'Usually the whole vault.';

  @override
  String get backupAll => 'The whole vault';

  @override
  String get backupSomeFolders => 'Only some folders';

  @override
  String get backupPickFolders => 'Tap the folders that go in.';

  @override
  String backupFolderCount(String name, int count) {
    return '$name · $count';
  }

  @override
  String get backupNothingPicked => 'Pick at least one folder.';

  @override
  String get backupStale => 'It\'s been a while since your last backup.';

  @override
  String get backupPasswordTitle => 'Give it a password';

  @override
  String get backupPasswordSubtitle =>
      'It\'s asked for when opening it on any device. If you forget it, the backup won\'t open.';

  @override
  String get backupPasswordRepeat => 'Repeat the password';

  @override
  String get backupPasswordMismatch => 'The two passwords don\'t match.';

  @override
  String get backupCreate => 'Create backup';

  @override
  String get backupDoneTitle => 'Backup ready';

  @override
  String get backupDoneShared => 'Keep it somewhere safe, off this device.';

  @override
  String get flowNext => 'Next';

  @override
  String get flowDone => 'Done';

  @override
  String get importFromTitle => 'Where are they from?';

  @override
  String get importFromSubtitle =>
      'Nothing is saved until you pick what goes in.';

  @override
  String get importFromBackup => 'A SoloKey backup';

  @override
  String get importFromBackupDetail => 'A .skvault file, with its password';

  @override
  String get importFromCsv => 'Passwords from another app';

  @override
  String get importFromCsvDetail =>
      'A CSV from Chrome, Firefox, Bitwarden or 1Password';

  @override
  String get importFromOtp => 'Authenticators';

  @override
  String get importFromOtpDetail => 'A file with otpauth:// links';

  @override
  String get importChooseFile => 'Choose the file';

  @override
  String get importWhatTitle => 'What goes in?';

  @override
  String importWhatSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The file has $count items.',
      one: 'The file has 1 item.',
    );
    return '$_temp0';
  }

  @override
  String importSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count entries weren\'t understood and won\'t go in.',
      one: '1 entry wasn\'t understood and won\'t go in.',
    );
    return '$_temp0';
  }

  @override
  String get importModeMerge => 'Add to what I have';

  @override
  String get importModeReplace => 'Replace everything';

  @override
  String get importModeReplaceDetail =>
      'Erases what\'s in the vault and keeps only what\'s in the file.';

  @override
  String get importNothing => 'The file has nothing SoloKey understands.';

  @override
  String get importDoneTitle => 'Import done';

  @override
  String get transferErrNoPassword => 'The password is missing.';

  @override
  String get transferErrWrongPassword =>
      'That\'s not the backup\'s password, or the file is damaged.';

  @override
  String get transferErrLegacy =>
      'This backup is from v1 and only opens in the vault it came from.';

  @override
  String get transferErrNewer =>
      'The backup is from a newer SoloKey. Update the app.';

  @override
  String get transferErrCorrupt =>
      'The file isn\'t a SoloKey backup or it\'s damaged.';

  @override
  String get transferErrUnreadable =>
      'The file can\'t be read: it must be UTF-8 text up to 16 MiB.';

  @override
  String get transferErrLocked => 'The vault is locked.';

  @override
  String transferErrOther(String detail) {
    return 'It didn\'t work: $detail';
  }

  @override
  String get transferTypePasswords => 'Passwords';

  @override
  String get transferTypeApiKeys => 'API keys';

  @override
  String get transferTypeSecureNotes => 'Secure notes';

  @override
  String get transferTypeTotp => 'Authenticators';

  @override
  String get transferTypePasskeys => 'Passkeys';

  @override
  String get transferTypeSshKeys => 'SSH keys';

  @override
  String get transferOverwriteTitle => 'Overwrite vault?';

  @override
  String get transferOverwriteBody =>
      'This will delete ALL current credentials and replace them with those from the file. This operation cannot be undone.';

  @override
  String get transferOverwriteConfirm => 'Overwrite';

  @override
  String get transferEncryptionInfo =>
      'The file is encrypted: only someone who knows the export password can open it.';

  @override
  String transferSavedTo(String path) {
    return 'Saved to: $path';
  }

  @override
  String transferSummary(int creds, int folders) {
    return '$creds credentials · $folders folders';
  }

  @override
  String get transferBackupPasswordLabel => 'Backup password';

  @override
  String get transferImportPasswordInfo =>
      'Enter the password you used when exporting. If the backup is from this same device, you can leave it empty.';

  @override
  String get transferImportModeLabel => 'Import mode';

  @override
  String get transferOtpauthNone =>
      'That file has no authenticators (otpauth:// links)';

  @override
  String get transferOtpauthMigrationUnsupported =>
      'Google Authenticator export QRs aren\'t supported. Export each account separately.';

  @override
  String transferDuplicatesWarning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected items already exist in your vault',
      one: '1 selected item already exists in your vault',
    );
    return '$_temp0';
  }

  @override
  String get transferNoFolder => 'No folder';

  @override
  String get transferSectionTypes => 'Credential types';

  @override
  String get transferSectionFolders => 'Folders';

  @override
  String get transferImportConfirm => 'Import selection';

  @override
  String get transferNothingSelected => 'Select at least one item to import';

  @override
  String get commonSearch => 'Search…';

  @override
  String get navSync => 'Sync';

  @override
  String get desktopNewFolderTooltip => 'New folder';

  @override
  String get desktopNewCredentialTooltip => 'New credential';

  @override
  String get trayShowVault => 'Show vault';

  @override
  String get trayExit => 'Exit';

  @override
  String get navSecureFiles => 'Secure files';

  @override
  String get secureFilesTitle => 'Secure files';

  @override
  String get secureFilesOpen => 'Open';

  @override
  String get secureFilesDropLine => 'You can also drag them into this window.';

  @override
  String get secureFilesEmptyTitle => 'No files yet';

  @override
  String get secureFilesEmptyDesc =>
      'Store SSH private keys, credentials.json or any other file, encrypted with your master password.';

  @override
  String get secureFilesAdd => 'Add file';

  @override
  String get secureFilesExport => 'Save copy';

  @override
  String get secureFilesDelete => 'Delete';

  @override
  String get secureFilesAuthReason => 'Verify your identity to access the file';

  @override
  String get secureFilesDeleteConfirmTitle => 'Delete file?';

  @override
  String secureFilesDeleteConfirmBody(String name) {
    return 'Delete \"$name\"? This permanently removes the encrypted file.';
  }

  @override
  String get secureFilesDeleted => 'File deleted';

  @override
  String get secureFilesSaved => 'File saved';

  @override
  String secureFilesAddedSummary(String name) {
    return 'Added $name';
  }

  @override
  String secureFilesAddError(String msg) {
    return 'Could not add file: $msg';
  }

  @override
  String secureFilesExportError(String msg) {
    return 'Could not export file: $msg';
  }

  @override
  String get secureFilesRename => 'Rename';

  @override
  String get secureFilesRenameTitle => 'Rename file';

  @override
  String get secureFilesSearchHint => 'Search files…';

  @override
  String get secureFilesSortRecent => 'Recent';

  @override
  String get secureFilesSortName => 'Name';

  @override
  String get secureFilesSortSize => 'Size';

  @override
  String get secureFilesEditNote => 'Edit note';

  @override
  String get secureFilesNoteHint =>
      'Note (not encrypted; do not put secrets here)';

  @override
  String get secureFilesNoResults => 'No results for your search';

  @override
  String get secureFilesMove => 'Move to folder';

  @override
  String get secureFilesMoveTitle => 'Move to folder';

  @override
  String get secureFilesFavorite => 'Favorite';

  @override
  String get secureFilesDropHint =>
      'Drop the files here to keep them encrypted';

  @override
  String secureFilesAddedCount(int count) {
    return 'Added $count file(s)';
  }

  @override
  String secureFilesTooLarge(String name, String limit) {
    return '\"$name\" exceeds the $limit limit and was skipped';
  }

  @override
  String secureFilesSkippedLarge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files skipped (too large)',
      one: '1 file skipped (too large)',
    );
    return '$_temp0';
  }

  @override
  String secureFilesProcessing(int done, int total) {
    return 'Encrypting $done of $total…';
  }

  @override
  String secureFilesPreviewError(String msg) {
    return 'Could not preview file: $msg';
  }

  @override
  String get secureFilesPreviewUnsupported =>
      'This file can\'t be shown as an image.';

  @override
  String secureFilesFileTypeLabel(String type) {
    return '$type file';
  }

  @override
  String get secureFilesFileGeneric => 'File';

  @override
  String get relativeNow => 'just now';

  @override
  String relativeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min ago',
      one: '1 min ago',
    );
    return '$_temp0';
  }

  @override
  String relativeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count h ago',
      one: '1 h ago',
    );
    return '$_temp0';
  }

  @override
  String relativeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count d ago',
      one: '1 d ago',
    );
    return '$_temp0';
  }

  @override
  String get homeNoHidden => 'You have no hidden credentials';

  @override
  String get detailHide => 'Hide';

  @override
  String get detailUnhide => 'Show in list';

  @override
  String get detailHidden => 'Credential hidden from the main list';

  @override
  String get detailUnhidden => 'Credential visible again';

  @override
  String get unlockApprovalSent =>
      'Request sent to your phone. Approve it there to unlock.';

  @override
  String get unlockApprovalNoDevice =>
      'No phone connected. Open SoloKey on your phone on the same Wi-Fi network.';

  @override
  String get syncTitle => 'Sync';

  @override
  String get syncV1Title => 'Link your devices again';

  @override
  String get syncV1Message =>
      'This device was linked with SoloKey 1. SoloKey 2 uses a new connection: link them again with the QR code.';

  @override
  String get syncPeerV1 =>
      'The other device has SoloKey 1. Update both to SoloKey 2 to sync.';

  @override
  String get syncPeerOther =>
      'The other device has a different SoloKey version. Update both to the same one to sync.';

  @override
  String get syncPeerV2Reply =>
      'The computer has SoloKey 2. Update this device to SoloKey 2 to sync.';

  @override
  String get syncLinkedTitle => 'Linked';

  @override
  String syncLastSync(String when) {
    return 'Last sync: $when';
  }

  @override
  String get syncNeverSynced => 'Not synced yet';

  @override
  String get syncNow => 'Sync now';

  @override
  String get syncSyncing => 'Syncing…';

  @override
  String syncNowRequested(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sync requested from $count phones',
      one: 'Sync requested from 1 phone',
    );
    return '$_temp0';
  }

  @override
  String get syncNowNoDevices =>
      'No phones connected. Open SoloKey on the phone, on the same Wi-Fi network.';

  @override
  String get syncDone => 'Done: both devices now match.';

  @override
  String get syncDevicesTitle => 'Devices';

  @override
  String get syncNoDevices =>
      'No phone connected right now. It connects on its own when SoloKey is open on the same Wi-Fi network.';

  @override
  String get syncDeviceConnected => 'Connected';

  @override
  String get syncDeviceSyncing => 'Syncing';

  @override
  String get syncDeviceSynced => 'Up to date';

  @override
  String get syncDeviceOffline => 'Offline';

  @override
  String get syncLastRoundTitle => 'Last synced';

  @override
  String get syncRelativeNow => 'just now';

  @override
  String syncRelativeMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count min ago',
      one: '1 min ago',
    );
    return '$_temp0';
  }

  @override
  String syncRelativeHours(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count h ago',
      one: '1 h ago',
    );
    return '$_temp0';
  }

  @override
  String syncRelativeDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String syncFrom(String when, String device) {
    return '$when, from $device';
  }

  @override
  String syncCountAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new',
      one: '1 new',
    );
    return '$_temp0';
  }

  @override
  String syncCountUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changed',
      one: '1 changed',
    );
    return '$_temp0';
  }

  @override
  String syncCountRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count deleted',
      one: '1 deleted',
    );
    return '$_temp0';
  }

  @override
  String get syncNoChanges => 'No changes: they already matched';

  @override
  String get syncHistoryTitle => 'Recent syncs';

  @override
  String get syncActionAdded => 'New';

  @override
  String get syncActionUpdated => 'Changed';

  @override
  String get syncActionRemoved => 'Deleted';

  @override
  String get syncKindCredential => 'Credential';

  @override
  String get syncKindFolder => 'Folder';

  @override
  String get syncKindFile => 'File';

  @override
  String get syncLinkPhoneTitle => 'Link a phone';

  @override
  String get syncLinkAnotherPhone => 'Link another phone';

  @override
  String get syncQrHelp =>
      'On the phone open SoloKey, go to Settings, Sync and tap Scan QR.';

  @override
  String syncQrExpiresIn(String time) {
    return 'Expires in $time';
  }

  @override
  String syncQrAddress(String ip, int port) {
    return '$ip · port $port';
  }

  @override
  String get syncQrPreparing => 'Preparing the code…';

  @override
  String get syncQrExpired => 'The code expired';

  @override
  String get syncQrExpiredDetail =>
      'Each code lasts 10 minutes. Ask for a new one to link.';

  @override
  String get syncQrUsed => 'Done, the phone is linked';

  @override
  String get syncQrUsedDetail =>
      'Each code works once. For another phone, ask for a new one.';

  @override
  String get syncQrNew => 'New QR';

  @override
  String get syncQrShow => 'Show QR';

  @override
  String get syncQrReconnectNote =>
      'When you ask for a new QR, connected phones reconnect on their own.';

  @override
  String get syncLinkDeviceTitle => 'Link with another device';

  @override
  String get syncLinkAnotherDevice => 'Link another device';

  @override
  String get syncLinkDeviceHelp =>
      'Scan the QR code your computer shows in Sync. Between two phones, one taps Show my QR and the other scans it.';

  @override
  String get syncShowMyQr => 'Show my QR';

  @override
  String get syncQrHelpPhone =>
      'On the other phone open SoloKey, go to Sync and tap Scan QR. Keep this screen open while they sync.';

  @override
  String get syncNoDevicesPhone =>
      'No phone connected right now. Open Sync on both, on the same Wi-Fi network.';

  @override
  String get syncScanQr => 'Scan QR';

  @override
  String get syncConnecting => 'Connecting securely…';

  @override
  String get syncPairFailed => 'Could not link';

  @override
  String get syncPairFailedToken =>
      'The code was already used or expired. Ask for a new QR on the computer.';

  @override
  String get syncBadQr => 'That QR code is not from SoloKey.';

  @override
  String get syncServerFailed =>
      'Could not prepare the code. Check that you are connected to a network.';

  @override
  String get syncCouldNotConnect =>
      'Could not reach the computer. Check that it is on and on the same Wi-Fi network.';

  @override
  String get syncNotPairedYet =>
      'Not linked yet. Scan the QR code on the computer.';

  @override
  String get syncLocked => 'Unlock SoloKey to sync.';

  @override
  String get syncErrorGeneric => 'Could not sync. Try again.';

  @override
  String get syncRetry => 'Try again';

  @override
  String get syncUnlockTitle => 'Unlock the computer';

  @override
  String get syncUnlockDetail =>
      'With your fingerprint, without typing the password on the computer';

  @override
  String get syncBiometricReason => 'Confirm to unlock your computer';

  @override
  String get syncUnlockSent => 'Sent. The computer should unlock.';

  @override
  String get syncUnlockRelink =>
      'The computer no longer recognizes this phone for unlocking. Remove the link and link again with the computer unlocked.';

  @override
  String get syncUnlockFailed =>
      'The computer did not unlock. Type the master password on it.';

  @override
  String get syncAuthCancelled => 'Fingerprint check cancelled.';

  @override
  String get syncNoToken =>
      'Link again with the computer unlocked to use this.';

  @override
  String get syncRemoteUnlockReceived => 'A phone unlocked this computer.';

  @override
  String get syncClientConnecting => 'A phone is connecting…';

  @override
  String get syncLinkSection => 'Link';

  @override
  String get syncRemoveLink => 'Remove link';

  @override
  String get syncRemoveLinkDetail =>
      'The devices stop syncing. Your data stays.';

  @override
  String get syncRemoveConfirmTitle => 'Remove the link?';

  @override
  String get syncRemoveConfirmMessage =>
      'To sync again you will need to link again with the QR code.';

  @override
  String get syncRemove => 'Remove';

  @override
  String get auditIssueTooShortTitle => 'Password too short';

  @override
  String get auditIssueTooShortDesc => 'It has fewer than 8 characters.';

  @override
  String get auditIssueWeakTitle => 'Weak password';

  @override
  String get auditIssueWeakLettersDesc =>
      'Only letters, no numbers or symbols.';

  @override
  String get auditIssueWeakNumbersDesc => 'Only numbers.';

  @override
  String get auditIssueReusedTitle => 'Reused password';

  @override
  String get auditIssueReusedDesc =>
      'This password is used on multiple accounts.';

  @override
  String get auditIssueBreachedTitle => 'Leaked password';

  @override
  String auditIssueBreachedDesc(int count) {
    return 'This password appears in $count data breaches online. Change it now!';
  }

  @override
  String get auditIssueNoPasswordTitle => 'No password saved';

  @override
  String get auditIssueNoPasswordDesc =>
      'This credential has no password stored.';

  @override
  String get auditIssueRotationTitle => 'Rotation required';

  @override
  String auditIssueRotationDesc(int days, int interval) {
    return 'Expired $days days ago (set every $interval days).';
  }

  @override
  String get auditIssueStaleTitle => 'Old password';

  @override
  String auditIssueStaleDesc(int days) {
    return 'Not updated in over 6 months ($days days).';
  }

  @override
  String get notifRotationChannelName => 'Rotation reminders';

  @override
  String get notifRotationChannelDesc =>
      'Alerts when a password should be rotated for security.';

  @override
  String get notifRotationTitle => 'Password rotation required';

  @override
  String notifRotationBody(String title) {
    return 'Your password for \"$title\" has expired. Change it now for security.';
  }

  @override
  String notifRotationBodyCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count passwords are due for a change. Open SoloKey to see which.',
      one: 'A password is due for a change. Open SoloKey to see which.',
    );
    return '$_temp0';
  }

  @override
  String get notifActionChangePassword => 'Change password';

  @override
  String get notifActionSnooze3d => 'Snooze 3 days';

  @override
  String get notifApprovalTitle => 'Approve sign-in';

  @override
  String get notifApprovalBody =>
      'Your computer is asking to unlock. Tap to approve.';

  @override
  String notifApprovalBodyNamed(String name) {
    return 'Unlock \"$name\"? Tap to approve.';
  }

  @override
  String get notifSyncTitle => 'Vault synced';

  @override
  String notifSyncBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes synced',
      one: '1 change synced',
    );
    return '$_temp0';
  }

  @override
  String get v1CopyTitle => 'A copy of the previous version was kept';

  @override
  String v1CopyBody(String path) {
    return 'When updating, SoloKey kept the old vault exactly as it was, in $path. It opens with that day\'s master password and recovery code: if everything is in place, delete it.';
  }

  @override
  String get v1CopyHomeBody =>
      'Check it in Settings and delete it if you no longer need it.';

  @override
  String get v1CopySee => 'See in Settings';

  @override
  String get v1CopyDelete => 'Delete the copy';

  @override
  String get v1CopyDeleteConfirmTitle =>
      'Delete the copy of the previous version?';

  @override
  String get v1CopyDeleteConfirmMessage =>
      'This can\'t be undone. Your current vault doesn\'t change.';

  @override
  String get v1CopyDeleted => 'Copy deleted';

  @override
  String get v1CopyDeleteFailed => 'The copy couldn\'t be deleted. Try again.';
}
