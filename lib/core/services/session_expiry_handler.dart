import 'dart:async';
import 'package:flutter/material.dart';
import 'odoo_session_manager.dart';
import '../utils/global_keys.dart';
import '../utils/provider_utils.dart';
import '../../features/login/pages/server_setup_screen.dart';

/// Signs the user out once the server has ended their session (an Odoo
/// "Log out" of the device, or a `db_name` change) and opens the server
/// screen with [SessionEndedException.userMessage].
///
/// Only the active account is signed out: the saved accounts and the last
/// server and database stay. The session is also checked when the app comes
/// back from the background, when no call has failed yet.
class SessionExpiryHandler {
  SessionExpiryHandler._();

  static final _ResumeCheck _resumeCheck = _ResumeCheck();
  static bool _observing = false;

  /// Registers the sign-out as the session-expired callback of
  /// [OdooSessionManager], and the session check on resume.
  ///
  /// Call once at app start-up.
  static void init() {
    OdooSessionManager.setSessionExpiredCallback(_signOut);
    if (!_observing) {
      WidgetsBinding.instance.addObserver(_resumeCheck);
      _observing = true;
    }
  }

  static Future<void> _signOut() async {
    final context = navigatorKey.currentContext;
    // The app-wide feature providers are top-level singletons that would
    // otherwise keep the signed-out account's data and timers, as on logout.
    if (context != null && context.mounted) {
      try {
        await resetAllAppProviders(context);
      } catch (_) {}
    }

    await OdooSessionManager.logout(keepOtherAccounts: true);

    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => const ServerSetupScreen(
          initialError: SessionEndedException.userMessage,
        ),
      ),
      (route) => false,
    );
  }
}

/// Checks the session when the app returns after being paused, such as after
/// the user logged this device out in Odoo from another one.
class _ResumeCheck with WidgetsBindingObserver {
  bool _wasPaused = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _wasPaused = true;
    } else if (state == AppLifecycleState.resumed && _wasPaused) {
      _wasPaused = false;
      unawaited(OdooSessionManager.verifySession());
    }
  }
}
