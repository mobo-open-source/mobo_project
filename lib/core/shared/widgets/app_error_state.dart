import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'package:mobo_project/core/utils/color_constants.dart';

/// Centered error placeholder with a Lottie animation, title, subtitle and an optional Retry button.
class AppErrorState extends StatelessWidget {
  final String title;
  final String subtitle;
  /// Called when Retry is tapped. The button is hidden when null.
  final VoidCallback? onRetry;

  const AppErrorState({
    super.key,
    this.title = 'Something went wrong',
    this.subtitle = 'Please check your connection and try again.',
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isSmall = screenHeight < 700;
    final lottieWidth = isSmall ? 200.0 : 260.0;
    final topPad = isSmall ? 16.0 : 32.0;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          top: topPad,
          left: 24,
          right: 24,
          bottom: 24,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Lottie.asset(
                'assets/lotties/Error 404.json',
                width: lottieWidth,
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 24),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ColorConstants.primaryRed,
                    side: const BorderSide(color: ColorConstants.primaryRed),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 32, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    minimumSize: const Size(160, 44),
                  ),
                  onPressed: onRetry,
                  child: const Text(
                    'Retry',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: ColorConstants.primaryRed,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
