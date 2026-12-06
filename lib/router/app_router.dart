import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/di/injection.dart';
import '../core/infrastructure/vault/vault_store.dart';
import '../core/services/notification_navigation.dart';
import '../features/credentials/presentation/credential_detail_screen.dart';
import '../features/credentials/presentation/credential_form_screen.dart';
import '../features/credentials/presentation/home_screen.dart';
import '../features/credentials/presentation/password_history_screen.dart';
import '../features/autofill/presentation/autofill_onboarding_screen.dart';
import '../features/autofill/presentation/quick_fill_screen.dart';
import '../features/vault_transfer/presentation/backup_flow_screen.dart';
import '../features/vault_transfer/presentation/import_flow_screen.dart';
import '../features/secure_files/presentation/secure_files_screen.dart';
import '../features/settings/presentation/settings_screen.dart';
import '../features/vault_access/application/recovery_practice.dart';
import '../features/vault_access/application/vault_state_provider.dart';
import '../features/vault_access/presentation/recovery_practice_screen.dart';
import '../features/vault_access/presentation/recovery_screen.dart';
import '../features/vault_access/presentation/recovery_update_screen.dart';
import '../features/vault_access/presentation/setup_screen.dart';
import '../features/vault_access/presentation/splash_screen.dart';
import '../features/vault_access/presentation/unlock_screen.dart';
import '../features/credentials/presentation/qr_scanner_screen.dart';
import '../features/sync/presentation/sync_screen.dart';

// ── Route constants ───────────────────────────────────────────────────────────

abstract final class AppRoutes {
  static const splash = '/';
  static const setup = '/setup';
  static const unlock = '/unlock';
  static const recovery = '/recovery';
  static const recoveryUpdate = '/recovery-update';
  static const recoveryPractice = '/recovery-practice';
  static const home = '/home';
  static const credentialDetail = '/credentials/:id';
  static const passwordHistory = '/credentials/:id/history';
  static const credentialEdit = '/credentials/:id/edit';
  static const credentialCreate = '/credentials/create';
  static const settings = '/settings';
  static const qrScanner = '/qr-scanner';
  static const backup = '/backup';
  static const importData = '/import';
  static const secureFiles = '/secure-files';
  static const autofillOnboarding = '/autofill-onboarding';
  static const quickFill = '/quick-fill';
  static const sync = '/sync';
}

// ── RouterNotifier ────────────────────────────────────────────────────────────
// Wraps the VaultState into a ChangeNotifier so GoRouter can listen to it
// WITHOUT recreating the router instance on every state change.

class _RouterNotifier extends ChangeNotifier {
  _RouterNotifier(this._ref) {
    _ref.listen<VaultState>(vaultNotifierProvider, (_, _) => notifyListeners());
  }

  final Ref _ref;

  VaultState get _state => _ref.read(vaultNotifierProvider);

  String? redirect(_, GoRouterState routerState) {
    final vaultState = _state;

    // While loading never redirect — avoid interrupting async unlock flows
    final isLoading = vaultState.maybeWhen(
      loading: () => true,
      orElse: () => false,
    );
    if (isLoading) return null;

    final isUnlocked = vaultState.maybeWhen(
      unlocked: (_) => true,
      orElse: () => false,
    );

    final loc = routerState.matchedLocation;

    final onProtected =
        loc.startsWith('/home') ||
        loc.startsWith('/credentials') ||
        loc.startsWith('/password') ||
        loc.startsWith('/settings') ||
        loc.startsWith('/qr-scanner') ||
        loc.startsWith('/backup') ||
        loc.startsWith('/import') ||
        loc.startsWith('/secure-files') ||
        loc.startsWith('/autofill-onboarding') ||
        loc.startsWith('/quick-fill') ||
        loc.startsWith('/sync') ||
        loc == AppRoutes.recoveryUpdate ||
        loc == AppRoutes.recoveryPractice;

    // Redirect to unlock if trying to access protected routes while locked
    if (onProtected && !isUnlocked) return AppRoutes.unlock;

    // Tras migrar una v1 con código de recuperación, nada se abre hasta guardar
    // el nuevo (ni atajos ni notificaciones).
    if (isUnlocked) {
      final pending = getIt.isRegistered<VaultStore>() &&
          getIt<VaultStore>().recoveryUpdatePending;
      if (pending) {
        return loc == AppRoutes.recoveryUpdate ? null : AppRoutes.recoveryUpdate;
      }
      if (loc == AppRoutes.recoveryUpdate) return AppRoutes.home;
    }

    // PAN-14: cada tres meses, al entrar a la bóveda, practicar el código de
    // recuperación. Solo al ir a la bóveda: atajos, autocompletar y avisos
    // siguen directo.
    final practiceDue = isUnlocked &&
        getIt.isRegistered<RecoveryPractice>() &&
        getIt<RecoveryPractice>().due;
    if (practiceDue &&
        (loc == AppRoutes.unlock ||
            loc == AppRoutes.splash ||
            loc == AppRoutes.home)) {
      return AppRoutes.recoveryPractice;
    }

    // If already unlocked and still on unlock/splash, go home
    if (isUnlocked && (loc == AppRoutes.unlock || loc == AppRoutes.splash)) {
      return AppRoutes.home;
    }

    return null;
  }
}

// ── Stable provider — GoRouter is created ONCE, never recreated ───────────────

final appRouterProvider = Provider<GoRouter>((ref) {
  final notifier = _RouterNotifier(ref);

  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    navigatorKey: rootNavigatorKey,
    debugLogDiagnostics: false,
    refreshListenable: notifier,
    redirect: notifier.redirect,
    routes: [
      GoRoute(path: AppRoutes.splash, builder: (_, _) => const SplashScreen()),
      GoRoute(path: AppRoutes.setup, builder: (_, _) => const SetupScreen()),
      GoRoute(path: AppRoutes.unlock, builder: (_, _) => const UnlockScreen()),
      GoRoute(path: AppRoutes.home, builder: (_, _) => const HomeScreen()),
      GoRoute(
        path: AppRoutes.credentialCreate,
        builder: (_, _) => const CredentialFormScreen(),
      ),
      GoRoute(
        path: AppRoutes.credentialDetail,
        builder: (context, state) =>
            CredentialDetailScreen(credentialId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.passwordHistory,
        builder: (context, state) =>
            PasswordHistoryScreen(credentialId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.credentialEdit,
        builder: (_, state) =>
            CredentialFormScreen(existingId: state.pathParameters['id']),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, _) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.recovery,
        builder: (_, _) => const RecoveryScreen(),
      ),
      GoRoute(
        path: AppRoutes.recoveryUpdate,
        builder: (_, _) => const RecoveryUpdateScreen(),
      ),
      GoRoute(
        path: AppRoutes.recoveryPractice,
        builder: (_, _) => const RecoveryPracticeScreen(),
      ),
      GoRoute(
        path: AppRoutes.qrScanner,
        builder: (_, _) => const QrScannerScreen(),
      ),
      GoRoute(
        path: AppRoutes.backup,
        builder: (_, _) => const BackupFlowScreen(),
      ),
      GoRoute(
        path: AppRoutes.importData,
        builder: (_, _) => const ImportFlowScreen(),
      ),
      GoRoute(
        path: AppRoutes.secureFiles,
        builder: (_, _) => const SecureFilesScreen(),
      ),
      GoRoute(
        path: AppRoutes.autofillOnboarding,
        builder: (_, _) => const AutofillOnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.quickFill,
        builder: (_, _) => const QuickFillScreen(),
      ),
      GoRoute(path: AppRoutes.sync, builder: (_, _) => const SyncScreen()),
    ],
  );

  ref.onDispose(() {
    notifier.dispose();
    router.dispose();
  });

  return router;
});
