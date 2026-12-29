import 'package:flutter/material.dart';
import 'saving_dialog.dart';

/// Reusable loading dialog (same UI as [SavingDialog]).
class LoadingDialog {
  /// Shows a non-dismissible loading dialog with [message], or 'Please wait' when empty. Close it with [hide].
  static void show(BuildContext context, {String? message}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: SavingDialog.buildContent(
          ctx,
          title: (message == null || message.trim().isEmpty)
              ? 'Please wait'
              : message,
        ),
      ),
    );
  }

  /// Closes the topmost route if one can be popped (intended to dismiss the dialog opened by [show]).
  static void hide(BuildContext context) {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }
}
