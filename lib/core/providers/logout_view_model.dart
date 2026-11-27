import 'package:flutter/material.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:provider/provider.dart';
import '../services/session_service.dart';
import '../utils/provider_utils.dart';
import '../../features/settings/providers/settings_provider.dart';
import '../shared/widgets/loaders/loading_widget.dart';
import '../../app/app_entry.dart';

/// View model responsible for handling the logout process.
///
/// This includes showing confirmation dialogs, clearing provider states,
/// and coordinating with [SessionService] to terminate the session.
class LogoutViewModel extends ChangeNotifier {
  /// Confirms logout with the user via a dialog and proceeds if accepted.
  Future<void> confirmLogout(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? Colors.grey[900] : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: Text(
          'Confirm Logout',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black,
            fontSize: 18,
          ),
        ),
        content: Text(
          'Are you sure you want to log out? Your session will be ended.',
          style: TextStyle(
            fontWeight: FontWeight.w400,
            color: isDark ? Colors.grey[300] : Colors.grey[700],
            fontSize: 15,
            height: 1.4,
          ),
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      foregroundColor: ColorConstants.primaryRed,
                      side: const BorderSide(
                        color: ColorConstants.primaryRed,
                        width: 1.5,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 16,
                        color: ColorConstants.primaryRed,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: ColorConstants.primaryRed,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    child: const Text(
                      'Log Out',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await _performLogout(context);
    }
  }

  /// The internal execution logic for the logout process.
  ///
  /// Clears associated providers, shows a non-dismissible loading dialog,
  /// calls the [SessionService] logout method, and navigates to the root entry.
  Future<void> _performLogout(BuildContext context) async {
    BuildContext? dialogContext;
    final navigator = Navigator.of(context);

    // Capture all provider references BEFORE any awaits
    SessionService? sessionService;
    try {
      sessionService = context.read<SessionService>();
    } catch (_) {}

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final color = isDark
            ? Colors.white
            : Theme.of(context).colorScheme.primary;
        return PopScope(
          canPop: false,
          child: Dialog(
            backgroundColor: isDark ? Colors.grey[900] : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            elevation: 8,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    padding: const EdgeInsets.all(16),
                    child: Builder(
                      builder: (_) {
                        final reduceMotion =
                            context.read<SettingsProvider>().reduceMotion;
                        if (reduceMotion) {
                          return Icon(
                            Icons.hourglass_empty_rounded,
                            color: color,
                            size: 50,
                          );
                        }
                        return LoadingWidget(
                          size: 50,
                          color: color,
                          variant: LoadingVariant.staggeredDots,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Logging out...',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Please wait while we process your request.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.grey[300] : Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    // Small delay to let the dialog render smoothly
    await Future.delayed(const Duration(milliseconds: 900));

    // Wipe every user-scoped provider and on-disk cache belonging to the
    // outgoing account so no stale tasks/projects/timesheets/company selection
    // bleed into the next user's session. Safe to do now because the loading
    // dialog is already on screen, so any context unmount caused by the reset
    // cannot interrupt navigation (we use the pre-captured navigator below).
    if (context.mounted) {
      try {
        await resetAllAppProviders(context);
      } catch (_) {}
    }

    // Perform logout using the pre-captured SessionService reference
    await sessionService?.logout();

    // Close loading dialog
    if (dialogContext != null && dialogContext!.mounted) {
      Navigator.of(dialogContext!).pop();
    }

    // Navigate to AppEntry
    // We use the captured navigator instance to ensure navigation happens
    // even if the original widget context was unmounted during the logout.
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AppEntry()),
      (route) => false,
    );

    // Show success message using the root navigator's context if possible,
    // or just assume the next screen (AppEntry) will handle its own state.
    // Note: CustomSnackbar.showSuccess(context, ...) might fail if context is unmounted.
  }
}
