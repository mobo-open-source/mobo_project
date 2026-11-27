import 'package:flutter/material.dart';
import 'saving_dialog.dart';

/// Reusable loading dialog (same UI as [SavingDialog]).
class LoadingDialog {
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

  static void hide(BuildContext context) {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }
}
