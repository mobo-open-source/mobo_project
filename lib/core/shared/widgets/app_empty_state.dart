import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../config/app_colors.dart';

/// Centered empty-list placeholder with a Lottie animation, a title, an optional
/// subtitle and an optional outlined action button. Adapts its animation size on
/// short screens.
class AppEmptyState extends StatelessWidget {
  final String title;
  final String subtitle;
  /// Called when the action button is tapped. The button is hidden when null.
  final VoidCallback? onAction;
  /// Label of the action button (defaults to 'Clear All Filters').
  final String actionLabel;

  const AppEmptyState({
    super.key,
    required this.title,
    this.subtitle = '',
    this.onAction,
    this.actionLabel = 'Clear All Filters',
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final isSmall = screenHeight < 700;
    final lottieWidth = isSmall ? 180.0 : 240.0;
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
                'assets/lotties/empty ghost.json',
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
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
              ],
              if (onAction != null) ...[
                const SizedBox(height: 20),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: primaryColor,
                    side: const BorderSide(color: primaryColor, width: 1.5),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: onAction,
                  child: Text(
                    actionLabel,
                    style: const TextStyle(
                      color: primaryColor,
                      fontWeight: FontWeight.w500,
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
