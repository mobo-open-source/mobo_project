import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/config/app_colors.dart';
import 'package:mobo_project/core/widgets/mobo_button.dart';
import 'package:mobo_project/features/timesheet/provider/timesheet_provider.dart';

/// "Discard Timer?" confirmation; discards the active timer if confirmed.
Future<void> showDiscardTimerDialog(
  BuildContext context,
  TimesheetProvider provider,
) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Warning icon above the title, as in the event app's discard
            // dialog (CommonDialog with topIconCentered). The brand colour in
            // both themes.
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const HugeIcon(
                  icon: HugeIcons.strokeRoundedAlert02,
                  size: 26,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Discard Timer?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'This will permanently discard the running timer and all recorded time. This action cannot be undone.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: MoboButton.secondary(
                    label: 'Cancel',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: MoboButton.primary(
                    label: 'Discard',
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      provider.discardTimer();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
