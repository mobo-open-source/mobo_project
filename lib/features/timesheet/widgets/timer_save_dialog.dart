import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/utils/color_constants.dart';

import 'package:mobo_project/core/widgets/mobo_button.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import '../provider/timesheet_provider.dart';
import '../utils/timesheet_save_feedback.dart';

String _formatDuration(Duration duration) {
  String twoDigits(int n) => n.toString().padLeft(2, "0");
  return "${twoDigits(duration.inHours)}:${twoDigits(duration.inMinutes.remainder(60))}:${twoDigits(duration.inSeconds.remainder(60))}";
}

/// Shows a bottom-sheet style dialog when the user tries to start a new task
/// timer while one is already running or paused.
///
/// Three choices:
/// - **Cancel**          : close the sheet, old timer keeps its state
/// - **Discard & Switch**: discard the old timer, immediately start new one
/// - **Save & Switch**   : save the old timer as a timesheet entry, then
///                         start the new one (description is optional)
///
/// [onSaved] is invoked after either "Discard & Switch" or "Save & Switch"
/// completes successfully so the caller can proceed to start the new timer.
Future<void> showTimerSwitchSaveDialog(
  BuildContext context,
  TimesheetProvider provider, {
  required String? previousTaskName,
  required String? newTaskName,
  required VoidCallback onSaved,
}) async {
  final controller = TextEditingController();
  final isDark = Theme.of(context).brightness == Brightness.dark;
  const primaryColor = ColorConstants.primaryRed;
  final stoppedDuration = provider.currentDuration;
  final stoppedLabel = previousTaskName?.trim().isNotEmpty == true
      ? previousTaskName!
      : (provider.activeTaskName ?? provider.activeProjectName ?? 'Previous timer');
  final newLabel =
      newTaskName?.trim().isNotEmpty == true ? newTaskName! : 'new task';

  // True while Discard / Save is in flight: ignores repeated taps (which used
  // to pop the route and start the new timer several times) and blocks
  // dismissing the dialog mid-save.
  final busy = ValueNotifier<bool>(false);
  // Entries are at least 1 minute: a shorter timer is still saved, as 1
  // minute (the button says so and the warning explains it).
  final isShort = stoppedDuration.inSeconds < 60;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) {
      return ValueListenableBuilder<bool>(
        valueListenable: busy,
        builder: (_, isBusy, child) => PopScope(
          canPop: !isBusy,
          child: child!,
        ),
        child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          // The title and the buttons stay pinned and only the middle scrolls,
          // so a tall body (the 1-minute warning, the on-screen keyboard)
          // can never push the buttons out of reach. The Dialog itself already
          // shrinks above the keyboard.
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Title row with close button ───────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          'Timer Already Running',
                          style: GoogleFonts.manrope(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : Colors.black,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          if (busy.value) return;
                          Navigator.pop(dialogContext);
                        },
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.10)
                                : Colors.black.withValues(alpha: 0.06),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Scrollable body ───────────────────────────────────────
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 12),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Switch flow: running task → new task
                        _TaskSwitchFlow(
                          isDark: isDark,
                          stoppedLabel: stoppedLabel,
                          stoppedDuration: stoppedDuration,
                          newLabel: newLabel,
                          primaryColor: primaryColor,
                        ),
                        const SizedBox(height: 20),

                        // Optional description
                        Text(
                          'Description (optional)',
                          style: GoogleFonts.manrope(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.grey[400] : Colors.grey[700],
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: controller,
                          autofocus: false,
                          style: GoogleFonts.manrope(
                            fontSize: 14,
                            color: isDark ? Colors.white : Colors.black,
                          ),
                          maxLines: 3,
                          decoration: InputDecoration(
                            hintText:
                                'What did you work on? (leave blank to skip)',
                            hintStyle: GoogleFonts.manrope(
                              fontSize: 13,
                              color: isDark ? Colors.grey[600] : Colors.grey[400],
                            ),
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF2A2A2A)
                                : const Color(0xFFF5F5F5),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.all(14),
                          ),
                        ),

                        if (isShort) ...[
                          const SizedBox(height: 16),
                          _MinDurationWarning(
                            isDark: isDark,
                            seconds: stoppedDuration.inSeconds,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // ── Buttons: Discard & Save side by side (always visible) ─
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: busy,
                    builder: (_, isBusy, __) => Row(
                      children: [
                        Expanded(
                          child: _DiscardButton(
                            isDark: isDark,
                            onPressed: isBusy
                                ? null
                                : () {
                                    busy.value = true;
                                    provider.discardTimer();
                                    if (dialogContext.mounted) {
                                      Navigator.of(dialogContext).pop();
                                    }
                                    onSaved();
                                  },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: MoboButton.primary(
                            label: isShort
                                ? 'Save as 1 min & Switch'
                                : 'Save & Switch',
                            isLoading: isBusy,
                            loadingLabel: 'Saving…',
                            onPressed: isBusy
                                ? null
                                : () async {
                                    final description =
                                        controller.text.trim().isEmpty
                                            ? 'Work on $stoppedLabel'
                                            : controller.text.trim();
                                    busy.value = true;
                                    try {
                                      await provider.stopTimer();
                                      final success = await provider
                                          .saveTimerAsTimesheet(
                                        description,
                                        roundUpToMinute: true,
                                      );
                                      // Success / queued-offline / Odoo's error.
                                      showTimesheetSaveFeedback(
                                          dialogContext, provider);
                                      if (!success) {
                                        // Nothing stored: keep the timer running.
                                        await provider.resumeTimer();
                                        busy.value = false;
                                        return;
                                      }
                                    } catch (_) {
                                      await provider.resumeTimer();
                                      busy.value = false;
                                      if (dialogContext.mounted) {
                                        CustomSnackbar.showError(
                                          dialogContext,
                                          'Failed to save timesheet. Please try again.',
                                        );
                                      }
                                      return;
                                    }
                                    if (dialogContext.mounted) {
                                      Navigator.of(dialogContext).pop();
                                    }
                                    onSaved();
                                  },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

// ── Minimum-duration warning ──────────────────────────────────────────────────

/// Warning banner shown when the timer being replaced ran under one minute and will be saved as one minute.
class _MinDurationWarning extends StatelessWidget {
  final bool isDark;
  final int seconds;

  const _MinDurationWarning({required this.isDark, required this.seconds});

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFFF5A623);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'This timer has only run ${seconds}s. Timesheet entries are at '
              'least 1 minute, so it will be saved as 1 minute. Or use '
              'Discard & Switch to drop it.',
              style: GoogleFonts.manrope(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.35,
                color: isDark ? Colors.orange[200] : const Color(0xFF8A5A00),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Task switch flow widget ───────────────────────────────────────────────────

/// Visual summary of the switch: the stopped task and its duration, then the new task being started.
class _TaskSwitchFlow extends StatelessWidget {
  final bool isDark;
  final String stoppedLabel;
  final Duration stoppedDuration;
  final String newLabel;
  final Color primaryColor;

  const _TaskSwitchFlow({
    required this.isDark,
    required this.stoppedLabel,
    required this.stoppedDuration,
    required this.newLabel,
    required this.primaryColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Section label ─────────────────────────────────────────────
        Text(
          'Switching timer',
          style: GoogleFonts.manrope(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
            color: isDark ? Colors.grey[500] : Colors.grey[500],
          ),
        ),
        const SizedBox(height: 10),

        // ── Currently running task (stop) ─────────────────────────────
        _TaskRow(
          isDark: isDark,
          label: stoppedLabel,
          badge: _formatDuration(stoppedDuration),
          badgeColor: primaryColor,
          iconColor: primaryColor,
          iconData: Icons.stop_circle_outlined,
          chipLabel: 'Running',
          chipColor: primaryColor,
        ),

        // ── Arrow connector ────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 18),
          child: Row(
            children: [
              Container(
                width: 2,
                height: 22,
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 10),
              Icon(
                Icons.arrow_downward_rounded,
                size: 16,
                color: isDark ? Colors.grey[500] : Colors.grey[400],
              ),
              const SizedBox(width: 6),
              Text(
                'will stop',
                style: GoogleFonts.manrope(
                  fontSize: 11,
                  color: isDark ? Colors.grey[500] : Colors.grey[400],
                ),
              ),
            ],
          ),
        ),

        // ── New task (start) ──────────────────────────────────────────
        _TaskRow(
          isDark: isDark,
          label: newLabel,
          badge: null,
          badgeColor: const Color(0xFF22C55E),
          iconColor: const Color(0xFF22C55E),
          iconData: Icons.play_circle_outline_rounded,
          chipLabel: 'Starting',
          chipColor: const Color(0xFF22C55E),
        ),
      ],
    );
  }
}

/// One row of [_TaskSwitchFlow] with an icon, label, optional badge and a status chip.
class _TaskRow extends StatelessWidget {
  final bool isDark;
  final String label;
  final String? badge;
  final Color badgeColor;
  final Color iconColor;
  final IconData iconData;
  final String chipLabel;
  final Color chipColor;

  const _TaskRow({
    required this.isDark,
    required this.label,
    required this.badge,
    required this.badgeColor,
    required this.iconColor,
    required this.iconData,
    required this.chipLabel,
    required this.chipColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? chipColor.withValues(alpha: 0.08)
            : chipColor.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: chipColor.withValues(alpha: isDark ? 0.18 : 0.14),
        ),
      ),
      child: Row(
        children: [
          Icon(iconData, color: iconColor, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.manrope(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (badge != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    badge!,
                    style: GoogleFonts.manrope(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: badgeColor,
                    ),
                  ),
                ],
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: chipColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              chipLabel,
              style: GoogleFonts.manrope(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: chipColor,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Outlined "Discard & Switch" button for the timer switch dialog.
class _DiscardButton extends StatelessWidget {
  final bool isDark;
  final VoidCallback? onPressed;

  const _DiscardButton({required this.isDark, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: ColorConstants.primaryRed,
        side: const BorderSide(color: ColorConstants.primaryRed, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(vertical: 14),
        minimumSize: const Size(0, 48),
      ),
      child: Text(
        'Discard & Switch',
        style: GoogleFonts.manrope(
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
