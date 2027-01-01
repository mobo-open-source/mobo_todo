import 'package:flutter/material.dart';

import 'package:mobo_todo/core/widget/bottom_navigation_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/routing/page_transition.dart';
import 'core/services/biometric_context_service.dart';
import 'core/services/connectivity_service.dart';
import 'core/services/connectivity_status.dart';
import 'core/services/odoo_session_manager.dart';
import 'core/services/session_service.dart';
import 'core/services/todo_access_service.dart';
import 'core/utils/database_expiry.dart';
import 'features/login/pages/app_lock_screen.dart';
import 'features/login/pages/server_setup_screen.dart';
import 'shared/widgets/dialogs/module_missing_dialog.dart';
import 'shared/widgets/loaders/loading_indicator.dart';

/// Entry point widget that resolves authentication state and routes the user
/// to the appropriate screen on app launch.
class AppEntry extends StatefulWidget {
  /// When true, the biometric prompt is bypassed for this navigation.
  final bool skipBiometric;

  const AppEntry({super.key, this.skipBiometric = false});

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  late Future<Map<String, dynamic>> _initFuture;
  bool _moduleDialogShown = false;

  @override
  void initState() {
    super.initState();
    ConnectivityService.instance.startMonitoring();
    ConnectivityStatus.instance.serverProbe = OdooSessionManager.pingServer;
    ConnectivityStatus.instance.start();
    _initFuture = _checkAuthStatus();
  }

  Future<Map<String, dynamic>> _checkAuthStatus() async {
    await SessionService.instance.initialize();
    final prefs = await SharedPreferences.getInstance();

    final session = SessionService.instance.currentSession;
    final isLoggedIn = session != null;
    final biometricEnabled = prefs.getBool('biometric_enabled') ?? false;

    bool sessionValid = false;
    bool signedOut = false;
    bool moduleMissingOnResume = false;
    bool sessionEnded = false;

    if (isLoggedIn) {
      sessionValid = await OdooSessionManager.isSessionValid();

      if (sessionValid) {
        try {
          // Through the session manager, so a session the server ended while
          // the app was closed signs out here rather than at the first screen.
          // A server that never answers one of these must not keep the app on
          // the loader: it opens as usual (see the last catch).
          const limit = Duration(seconds: 20);
          final sessionInfo = await OdooSessionManager.safeCallRPC(
            '/web/session/get_session_info',
            'call',
            {},
          ).timeout(limit);

          // The first check on a resumed session, from the answer just
          // received (no extra request) and ahead of the module and access
          // checks. The account whose database has expired is signed out —
          // this one only, not every saved account — and the server-setup
          // screen is told why.
          if (DatabaseExpiry.hasExpired(
            sessionInfo is Map ? sessionInfo['expiration_date'] : null,
          )) {
            await OdooSessionManager.logout();
            return {
              'isLoggedIn': false,
              'biometricEnabled': biometricEnabled,
              'moduleMissingOnResume': false,
              'databaseExpired': true,
              'sessionEnded': false,
            };
          }

          // Both checks fail open on a transient RPC error (see
          // TodoAccessService), so a flaky connection can no longer be
          // mistaken for "module missing" and sign the user out — which is
          // exactly what the previous `todoInstalled = false` default did
          // on every dropped request.

          final accessService = TodoAccessService();
          final todoInstalled = await accessService
              .isTodoModuleInstalled()
              .timeout(limit);
          final accessDenial = todoInstalled
              ? await accessService.checkUserAccess().timeout(limit)
              : null;

          if (todoInstalled && accessDenial == null) {
            final sessionService = SessionService.instance;
            final currentSession = await OdooSessionManager.getCurrentSession();

            if (currentSession != null) {
              await sessionService
                  .storeAccount(
                    currentSession,
                    currentSession.password,
                    markAsCurrent: true,
                  )
                  .timeout(limit, onTimeout: () {});
            }
          } else {
            // Both module-missing and portal/no-access are undone right
            // here rather than left for a dialog button to do later —
            // otherwise `isLoggedIn` stays true in prefs and every
            // subsequent app start re-hits and re-shows the same failure
            // forever with nothing the user can do about it.
            await OdooSessionManager.logout();
            signedOut = true;
            if (!todoInstalled) {
              moduleMissingOnResume = true;
            } else if (accessDenial != null) {
              TodoAccessService.setPendingSignOutMessage(accessDenial.message);
            }
          }
        } on SessionEndedException {
          // Already signed out by the session manager's handler.
          sessionEnded = true;
        } catch (e) {
          // A server that failed to answer says nothing about the session, the
          // module or the access: the app opens as usual, and its screens say
          // that the server can't be reached.
          if (ConnectivityStatus.isNetworkFailure(e)) {
            ConnectivityStatus.instance.reportNetworkFailure();
          }
        }
      }
    }

    return {
      'isLoggedIn': isLoggedIn && sessionValid && !signedOut && !sessionEnded,
      'biometricEnabled': biometricEnabled,
      'moduleMissingOnResume': moduleMissingOnResume,
      'databaseExpired': false,
      'sessionEnded': sessionEnded,
    };
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: LoadingIndicator()));
        }

        if (snapshot.hasError || snapshot.data == null) {
          return const ServerSetupScreen();
        }

        final data = snapshot.data!;
        final isLoggedIn = data['isLoggedIn'] as bool;
        final biometricEnabled = data['biometricEnabled'] as bool;
        final moduleMissingOnResume = data['moduleMissingOnResume'] as bool;
        final databaseExpired = data['databaseExpired'] as bool;
        final sessionEnded = data['sessionEnded'] as bool;

        if (sessionEnded) {
          return const ServerSetupScreen(
            initialError: SessionEndedException.userMessage,
          );
        }

        // Already signed out in `_checkAuthStatus`; the screen only needs to
        // say why.
        if (databaseExpired) {
          return const ServerSetupScreen(
            initialError: DatabaseExpiredException.message,
          );
        }

        final biometricContext = BiometricContextService();
        final shouldSkipBiometric =
            widget.skipBiometric || biometricContext.shouldSkipBiometric;

        if (isLoggedIn && biometricEnabled && !shouldSkipBiometric) {
          return AppLockScreen(
            onAuthenticationSuccess: () {
              Navigator.pushReplacement(
                context,
                dynamicRoute(context, const AppEntry(skipBiometric: true)),
              );
            },
          );
        }

        // The account was already signed out in `_checkAuthStatus` above —
        // this dialog is just a notification, so its own button only needs
        // to close it, not sign anything out or navigate itself. The old
        // version pushed a fresh ServerSetupScreen from a post-frame
        // callback *and* returned one, briefly stacking two of them.
        if (moduleMissingOnResume) {
          if (!_moduleDialogShown) {
            _moduleDialogShown = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) showModuleMissingDialog(context);
            });
          }
          return const ServerSetupScreen();
        }

        if (isLoggedIn) {
          return BottomNavig();
        }

        return const ServerSetupScreen();
      },
    );
  }
}
