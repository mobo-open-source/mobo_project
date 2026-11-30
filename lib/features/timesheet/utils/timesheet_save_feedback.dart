import 'package:flutter/material.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_project/core/utils/global_keys.dart';
import '../provider/timesheet_provider.dart';

/// Shows the snackbar for the outcome of the provider's most recent timesheet
/// save, so every save flow reports it the same way:
///
/// * saved on the server        → success
/// * queued (no connection)     → warning, entry will sync automatically
/// * rejected / failed          → error with Odoo's message
///
/// Uses the app-level navigator context when available so the message still
/// shows after the dialog/screen that triggered the save has closed.
void showTimesheetSaveFeedback(
  BuildContext context,
  TimesheetProvider provider, {
  bool isUpdate = false,
}) {
  final target = navigatorKey.currentContext ?? context;
  final result = provider.lastSaveResult;

  switch (result?.status) {
    case TimesheetSaveStatus.saved:
      CustomSnackbar.showSuccess(
        target,
        isUpdate ? 'Timesheet updated successfully' : 'Timesheet saved successfully',
      );
    case TimesheetSaveStatus.queuedOffline:
      CustomSnackbar.showWarning(
        target,
        'No connection to the server. The timesheet is saved on this device '
        'and will sync automatically when you are back online.',
      );
    case TimesheetSaveStatus.failed:
    case null:
      CustomSnackbar.showError(
        target,
        result?.message ?? 'Failed to save the timesheet. Please try again.',
      );
  }
}
