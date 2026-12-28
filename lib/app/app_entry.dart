import 'package:flutter/material.dart';
import 'package:mobo_project/app/main_shell.dart';
import 'package:mobo_project/core/services/module_validation_service.dart';
import 'package:mobo_project/core/widgets/module_missing_dailoque.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/shared/widgets/loaders/loading_indicator.dart';
import '../features/login/pages/get_started_screen.dart';
import '../features/login/pages/server_setup_screen.dart';
import '../features/login/pages/app_lock_screen.dart';
import '../core/services/session_service.dart';
import '../core/services/odoo_session_manager.dart';
import '../core/services/biometric_context_service.dart';
import '../core/routing/page_transition.dart';

/// Decides which screen to show after launch: the app-lock screen (when biometrics
/// are enabled), the main navigation for a valid session, the intro or server
/// setup for logged-out users. It also checks that the `project` and
/// `hr_timesheet` modules are installed, falling back to a previously stored
/// account or logging out if not.
class AppEntry extends StatefulWidget {
  /// When true, the biometric lock is skipped (used after it has just been passed).
  final bool skipBiometric;

  const AppEntry({super.key, this.skipBiometric = false});

  @override
  State<AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<AppEntry> {
  late Future<Map<String, dynamic>> _initFuture;
  bool _handledMissingModule = false;

  @override
  void initState() {
    super.initState();
    _initFuture = _checkAuthStatus();
  }

  Future<Map<String, dynamic>> _checkAuthStatus() async {
    await SessionService.instance.initialize();

    final prefs = await SharedPreferences.getInstance();
    final session = SessionService.instance.currentSession;

    final isLoggedIn = session != null;
    final biometricEnabled = prefs.getBool('biometric_enabled') ?? false;
    bool sessionValid = false;

    if (isLoggedIn) {
      sessionValid = await OdooSessionManager.isSessionValid();
    }

    Map<String, bool> moduleStatus = {};
    bool modulesInstalled = true;

    if (isLoggedIn && sessionValid) {
      // Only Odoo saying so makes a module missing. A server that fails or
      // hangs leaves this empty, and the app opens as usual.
      moduleStatus = await ModuleValidationService.instance
          .validateRequiredModules(forceRefresh: true)
          .timeout(const Duration(seconds: 15), onTimeout: () => {});
      // Required modules are "project" and "hr_timesheet"
      modulesInstalled = (moduleStatus['project'] ?? true) &&
                         (moduleStatus['hr_timesheet'] ?? true);
    }

    return {
      'isLoggedIn': isLoggedIn && sessionValid,
      'hasSeenGetStarted': prefs.getBool(GetStartedScreen.seenKey) ?? false,
      'biometricEnabled': biometricEnabled,
      'projectModuleInstalled': modulesInstalled,
      'moduleStatus': moduleStatus,
    };
  }

  /// Tries to restore the best available account from stored accounts,
  /// switching away from the current (incompatible) session.
  /// Returns true if successfully switched, false otherwise.
  Future<bool> _restorePreviousAccount() async {
    try {
      final sessionService = SessionService.instance;
      final currentSession = sessionService.currentSession;

      // Find an account that is NOT the current one
      final candidates = sessionService.storedAccounts.where((account) {
        final sameUrl = (account['serverUrl'] ?? account['url'])?.toString() ==
            currentSession?.serverUrl;
        final sameDb =
            account['database']?.toString() == currentSession?.database;
        final sameUser =
            account['userId']?.toString() == currentSession?.userId.toString();
        // Exclude the current (failed) account
        return !(sameUrl && sameDb && sameUser);
      }).toList();

      if (candidates.isEmpty) return false;

      // Prefer the most recently used account (first in list)
      final target = candidates.first;

      // Retrieve stored password
      final password =
          await sessionService.retrievePasswordWithMultiplePatterns(target);
      if (password == null || password.isEmpty) return false;

      final username =
          target['username']?.toString() ?? target['userName']?.toString() ?? '';
      final serverUrl =
          target['serverUrl']?.toString() ?? target['url']?.toString() ?? '';
      final database = target['database']?.toString() ?? '';

      if (serverUrl.isEmpty || database.isEmpty || username.isEmpty) return false;

      final newSession = await OdooSessionManager.authenticate(
        serverUrl: serverUrl,
        database: database,
        username: username,
        password: password,
      );

      if (newSession != null) {
        // Switch to the restored account
        await sessionService.updateSessionDirectly(newSession);

        // Remove the failed (no-project-module) account from stored accounts
        // so it doesn't linger in the account list
        if (currentSession != null) {
          final failedIndex = sessionService.storedAccounts.indexWhere((acc) {
            final sameUrl =
                (acc['serverUrl'] ?? acc['url'])?.toString() ==
                currentSession.serverUrl;
            final sameDb =
                acc['database']?.toString() == currentSession.database;
            final sameUser =
                acc['userId']?.toString() == currentSession.userId.toString();
            return sameUrl && sameDb && sameUser;
          });
          if (failedIndex != -1) {
            await sessionService.removeStoredAccount(failedIndex);
          }
        }

        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }


  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: LoadingIndicator()));
        }

        if (!snapshot.hasData) {
          return const ServerSetupScreen();
        }

        final isLoggedIn = snapshot.data!['isLoggedIn'] as bool;
        final biometricEnabled = snapshot.data!['biometricEnabled'] as bool;
        final projectModuleInstalled =
            snapshot.data!['projectModuleInstalled'] as bool? ?? false;

        final biometricContext = BiometricContextService();
        final shouldSkipBiometric =
            widget.skipBiometric || biometricContext.shouldSkipBiometric;

        if (biometricEnabled && isLoggedIn && !shouldSkipBiometric) {
          return AppLockScreen(
            onAuthenticationSuccess: () {
              Navigator.pushReplacement(
                context,
                dynamicRoute(context, const AppEntry(skipBiometric: true)),
              );
            },
          );
        }
        if (isLoggedIn && !projectModuleInstalled && !_handledMissingModule) {
          _handledMissingModule = true;

          WidgetsBinding.instance.addPostFrameCallback((_) async {
            if (!mounted) return;

            // Attempt to silently switch back to a previous account that has
            // the project module, rather than doing a full logout.
            final restored = await _restorePreviousAccount();

            if (!mounted) return;

            if (restored) {
              // Re-enter AppEntry with the restored session — it will pass the
              // project-module check this time.
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const AppEntry(skipBiometric: true)),
                (_) => false,
              );
              // Inform the user why the switch happened
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  final message = ModuleValidationService.instance
                      .getMissingModulesMessage(snapshot.data!['moduleStatus'] ?? {});
                  showModuleMissingDialog(context, message: message.isNotEmpty ? message : null);
                }
              });
            } else {
              // No prior account to restore — logout is unavoidable. The other
              // accounts stay: their server may only be down.
              await OdooSessionManager.logout(keepOtherAccounts: true);
              if (!mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const ServerSetupScreen()),
                (_) => false,
              );
              final message = ModuleValidationService.instance
                  .getMissingModulesMessage(snapshot.data!['moduleStatus'] ?? {});
              showModuleMissingDialog(context, message: message.isNotEmpty ? message : null);
            }
          });
        }
        if (isLoggedIn) {
          return const BottomNavig();
        }
        // First launch of this install: introduce the app before sign-in.
        if (snapshot.data!['hasSeenGetStarted'] != true) {
          return const GetStartedScreen();
        }
        return const ServerSetupScreen();
      },
    );
  }
}
