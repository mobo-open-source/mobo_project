import 'package:flutter/material.dart';
import 'package:loading_animation_widget/loading_animation_widget.dart';
import 'package:mobo_project/core/utils/color_constants.dart';

/// Blocking loading dialog, identical in layout to the Mobo Events app
/// loading dialog: 60dp tinted circle with a 30dp rotating-dots loader,
/// bold title and a muted subtitle.
///
/// [show] returns a function that closes the dialog; it is safe to call more
/// than once.
class SavingDialog {
  static VoidCallback show(
    BuildContext context, {
    required String title,
    String? message,
  }) {
    BuildContext? dialogContext;
    var closed = false;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogContext = ctx;
        return PopScope(
          canPop: false,
          child: buildContent(ctx, title: title, message: message),
        );
      },
    );

    return () {
      if (closed) return;
      closed = true;
      final ctx = dialogContext;
      if (ctx != null && ctx.mounted) Navigator.of(ctx).pop();
    };
  }

  static Widget buildContent(
    BuildContext context, {
    required String title,
    String? message,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const primary = ColorConstants.primaryRed;
    return Dialog(
      backgroundColor: isDark ? Colors.grey[900] : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              height: 60,
              width: 60,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? primary.withValues(alpha: 0.25)
                    : primary.withAlpha(30),
                shape: BoxShape.circle,
              ),
              child: LoadingAnimationWidget.fourRotatingDots(
                color: primary,
                size: 30,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
