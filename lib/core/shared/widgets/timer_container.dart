import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'blinking_widget.dart';

/// Self-contained timer card that matches the "Project Overview" timer UI.
///
/// Shows: project name + status chip (Live/Paused), task subtitle, elapsed
/// time inside a grey pill, a play/pause circle button, and Discard/Save
/// action buttons. Manages its own pulse animation for the Live indicator.
class TimerContainer extends StatefulWidget {
  /// Project the timer is running against; shown as the card heading.
  final String projectName;
  /// Optional task shown under the project name.
  final String? taskName;
  /// Elapsed time displayed as HH:MM:SS.
  final Duration elapsed;
  /// Whether the timer is currently running.
  final bool isRunning;
  /// Whether the timer is paused; switches the status chip from 'Live' to 'Paused' and the colours accordingly.
  final bool isPaused;
  /// Optional address text shown at the bottom of the card.
  final String? locationAddress;
  /// Called when the play/pause button is tapped.
  final VoidCallback onTogglePlayPause;
  /// Called when Discard is tapped.
  final VoidCallback onDiscard;
  /// Called when Save is tapped.
  final VoidCallback onSave;
  final bool isDark;
  /// Renders the smaller, condensed layout.
  final bool compact;

  const TimerContainer({
    super.key,
    required this.projectName,
    required this.elapsed,
    required this.isRunning,
    required this.isPaused,
    required this.onTogglePlayPause,
    required this.onDiscard,
    required this.onSave,
    required this.isDark,
    this.taskName,
    this.locationAddress,
    this.compact = false,
  });

  @override
  State<TimerContainer> createState() => _TimerContainerState();
}

class _TimerContainerState extends State<TimerContainer>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulse;
  late Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    String tw(int n) => n.toString().padLeft(2, '0');
    return '${tw(d.inHours)}:${tw(d.inMinutes.remainder(60))}:${tw(d.inSeconds.remainder(60))}';
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) return _buildCompact();

    final isDark = widget.isDark;

    final cardBg = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final elapsedBg =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF4F4F6);
    final timeColor = isDark ? Colors.white : Colors.black87;
    final saveBg = isDark ? Colors.white : const Color(0xFF1A1A1A);
    final saveFg = isDark ? Colors.black : Colors.white;

    final statusColor = widget.isPaused
        ? const Color(0xFFF5A623)
        : const Color(0xFF22C55E);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.grey.withValues(alpha: 0.15),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Header: project name + status chip ──────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.projectName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.manrope(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    if (widget.taskName != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.taskName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.manrope(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[500],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              BlinkingWidget(
                blinking: false,
                child: AnimatedBuilder(
                animation: _pulseAnim,
                builder: (_, __) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(
                      alpha: widget.isPaused
                          ? 0.12
                          : 0.08 + 0.10 * _pulseAnim.value,
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: statusColor.withValues(
                            alpha: widget.isPaused ? 1.0 : _pulseAnim.value,
                          ),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        widget.isPaused ? 'Paused' : 'Live',
                        style: GoogleFonts.manrope(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── Elapsed time row ─────────────────────────────────────────────
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: elapsedBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ELAPSED',
                        style: GoogleFonts.manrope(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                          color: isDark
                              ? Colors.grey[500]
                              : Colors.grey[500],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _fmt(widget.elapsed),
                        style: GoogleFonts.manrope(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          color: timeColor,
                          letterSpacing: 1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                // Play / Pause circle button
                GestureDetector(
                  onTap: widget.onTogglePlayPause,
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white : const Color(0xFF1A1A1A),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      widget.isPaused
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      color: isDark ? Colors.black : Colors.white,
                      size: 26,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // GPS location (optional)
          if (widget.locationAddress != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.location_on,
                  size: 13,
                  color: isDark ? Colors.grey[500] : Colors.grey[500],
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    widget.locationAddress!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.grey[500] : Colors.grey[500],
                    ),
                  ),
                ),
              ],
            ),
          ],

          const SizedBox(height: 14),

          // ── Action buttons ───────────────────────────────────────────────
          Row(
            children: [
               Expanded(
                child: OutlinedButton.icon(
                  onPressed: widget.onDiscard,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 16,
                    color: isDark ? Colors.white60 : Colors.black,
                  ),
                  label: Text(
                    'Discard',
                    style: GoogleFonts.manrope(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white60 : Colors.black,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.2)
                          : Colors.black,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: widget.onSave,
                  icon: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: saveFg,
                  ),
                  label: Text(
                    'Save Entry',
                    style: GoogleFonts.manrope(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: saveFg,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: saveBg,
                    foregroundColor: saveFg,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompact() {
    final isDark = widget.isDark;
    final cardBg = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final statusColor =
        widget.isPaused ? const Color(0xFFF5A623) : const Color(0xFF22C55E);
    final timeColor = isDark ? Colors.white : Colors.black87;
    final saveBg = isDark ? Colors.white : const Color(0xFF1A1A1A);
    final saveFg = isDark ? Colors.black : Colors.white;
    final mutedColor = isDark ? Colors.grey[500]! : Colors.grey[500]!;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.grey.withValues(alpha: 0.15),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
            padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── Top row: project info + elapsed + play/pause ──────
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.projectName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.manrope(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color:
                                    isDark ? Colors.white : Colors.black87,
                              ),
                            ),
                            if (widget.taskName != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                widget.taskName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.manrope(
                                  fontSize: 11,
                                  color: mutedColor,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Pulsing dot + elapsed time
                      BlinkingWidget(
                        blinking: false,
                        child: AnimatedBuilder(
                        animation: _pulseAnim,
                        builder: (_, __) => Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: statusColor.withValues(
                                  alpha: widget.isPaused
                                      ? 1.0
                                      : _pulseAnim.value,
                                ),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _fmt(widget.elapsed),
                              style: GoogleFonts.manrope(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: timeColor,
                                letterSpacing: 0.5,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      ),
                      const SizedBox(width: 10),
                      // Play / Pause circle button (36px)
                      GestureDetector(
                        onTap: widget.onTogglePlayPause,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF1A1A1A),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            widget.isPaused
                                ? Icons.play_arrow_rounded
                                : Icons.pause_rounded,
                            color: isDark ? Colors.black : Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // ── Bottom row: Discard + Save Entry ─────────────────
                  Row(
                    children: [
                       TextButton.icon(
                        onPressed: widget.onDiscard,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 14,
                          color: isDark ? Colors.white60 : Colors.black,
                        ),
                        label: Text(
                          'Discard',
                          style: GoogleFonts.manrope(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: isDark ? Colors.white60 : Colors.black,
                          ),
                        ),
                      ),
                      const Spacer(),
                      ElevatedButton.icon(
                        onPressed: widget.onSave,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: saveBg,
                          foregroundColor: saveFg,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: saveFg,
                        ),
                        label: Text(
                          'Save Entry',
                          style: GoogleFonts.manrope(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: saveFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
  );
  }
}
