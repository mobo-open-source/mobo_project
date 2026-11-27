import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'odoo_session_manager.dart';
import 'session_service.dart';
import '../utils/global_keys.dart';
import '../shared/widgets/dialogs/common_dialog.dart';
import '../../app/app_entry.dart';
import '../../features/company/providers/company_provider.dart';
import '../../features/profile/providers/profile_provider.dart';
import '../../features/project/provider/task_provider.dart';
import '../../features/project/provider/project_provider.dart';
import '../../features/timesheet/provider/timesheet_provider.dart';

/// Shows a blocking "please log in again" dialog when a silent
/// re-authentication attempt (using the password stored for the current
/// session) has been rejected by the server — i.e. the session has actually
/// expired and the cached credentials no longer work, so a fresh login is
/// unavoidable.
class SessionExpiryHandler {
  SessionExpiryHandler._();

  static bool _isDialogShowing = false;

  static void init() {
    OdooSessionManager.setSessionExpiredCallback(_show);
  }

  static void _show() {
    final context = navigatorKey.currentContext;
    if (context == null || _isDialogShowing) return;
    _isDialogShowing = true;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: CommonDialog(
          title: 'Session Expired',
          message: 'Your session has expired. Please log in again to continue.',
          destructivePrimary: true,
          primaryLabel: 'Log In Again',
          onPrimary: () => _logout(dialogContext),
        ),
      ),
    ).whenComplete(() => _isDialogShowing = false);
  }

  /// Replicates the exact logout sequence used by the Profile screen's
  /// Logout button (`SessionService.logout()`), then returns to `AppEntry`
  /// so the user lands back on the login/server-setup flow. Also resets the
  /// app-wide feature providers — they are top-level singletons that
  /// otherwise keep showing their last (session-expired) error/data after
  /// logging back in, since they are never rebuilt/disposed by navigation
  /// alone.
  static Future<void> _logout(BuildContext dialogContext) async {
    Navigator.of(dialogContext).pop();
    final context = navigatorKey.currentContext;

    await SessionService.instance.logout();

    if (context != null && context.mounted) {
      context.read<CompanyProvider>().reset();
      context.read<ProfileProvider>().resetState();
      context.read<TaskProvider>().clearTasks();
      context.read<ProjectProvider>().clearProjects();
      context.read<TimesheetProvider>().reset();

      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const AppEntry()),
        (route) => false,
      );
    }
  }
}
