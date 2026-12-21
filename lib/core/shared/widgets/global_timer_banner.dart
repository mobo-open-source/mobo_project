import 'package:flutter/material.dart';
import 'package:mobo_project/core/providers/main_navigation_provider.dart';
import 'package:mobo_project/core/shared/widgets/dialogs/discard_timer_dialog.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/utils/global_keys.dart';
import 'package:mobo_project/features/timesheet/provider/timesheet_provider.dart';
import 'package:provider/provider.dart';

/// Wraps the whole app and, while a timesheet timer is active (running or
/// paused), shows a minimal chip above the bottom navigation on every screen:
/// a status dot, the elapsed time and a pause / resume button. Tapping the chip
/// opens the dashboard's project overview (timer card with Discard / Save
/// Entry). While paused a close icon asks to discard the timer.
class GlobalTimerBanner extends StatefulWidget {
  final Widget child;

  const GlobalTimerBanner({super.key, required this.child});

  @override
  State<GlobalTimerBanner> createState() => _GlobalTimerBannerState();
}

class _GlobalTimerBannerState extends State<GlobalTimerBanner> {
  void _openDashboard() {
    final nav = navigatorKey.currentState;
    nav?.popUntil((r) => r.isFirst);
    context.read<MainNavigationProvider>().requestTimerFocus();
  }

  static String _fmt(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes.remainder(60))}:'
        '${two(d.inSeconds.remainder(60))}';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: splashActive,
      builder: (context, onSplash, _) =>
          onSplash ? widget.child : _buildWithChip(context),
    );
  }

  Widget _buildWithChip(BuildContext context) {
    final provider = context.watch<TimesheetProvider>();
    final child = widget.child;
    if (!provider.isTimerActive) return child;

    final media = MediaQuery.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final paused = provider.isPaused || !provider.isTimerRunning;
    final dot = paused ? Colors.orange : ColorConstants.primaryRed;

    return Stack(
      children: [
        child,
        Positioned(
          left: 0,
          right: 0,
          bottom: media.padding.bottom + 76, // above the bottom nav bar
          child: Center(
            child: Material(
              color: const Color(0xE6212121),
              // The chip is as dark as the dark-mode page, so it gets a thin
              // light outline there to stand out; light mode needs none.
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: isDark
                    ? BorderSide(
                        color: Colors.white.withValues(alpha: 0.30),
                        width: 1,
                      )
                    : BorderSide.none,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  InkWell(
                    borderRadius:
                        const BorderRadius.horizontal(left: Radius.circular(20)),
                    onTap: _openDashboard,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                                color: dot, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _fmt(provider.currentDuration),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => paused
                        ? provider.resumeTimer()
                        : provider.pauseTimer(),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                          6, 7, paused ? 4 : 12, 7),
                      child: Icon(
                        paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                        color: Colors.white70,
                        size: 18,
                      ),
                    ),
                  ),
                  if (paused)
                    InkWell(
                      borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(20)),
                      onTap: () {
                        final ctx = navigatorKey.currentContext;
                        if (ctx != null) showDiscardTimerDialog(ctx, provider);
                      },
                      child: const Padding(
                        padding: EdgeInsets.fromLTRB(4, 7, 12, 7),
                        child: Icon(Icons.close_rounded,
                            color: Colors.white70, size: 18),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
