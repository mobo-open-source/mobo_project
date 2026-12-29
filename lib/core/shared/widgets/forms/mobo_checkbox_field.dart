import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/utils/color_constants.dart';

/// Animated checkbox row for boolean form fields.
///
/// Features:
/// - Animated fill/border transition (150 ms)
/// - Primary red when checked, white tick (light and dark)
/// - Optional [subtitle] for extra context
/// - Tap anywhere on the row to toggle
class MoboCheckboxField extends StatelessWidget {
  final String label;
  /// Secondary text shown under [label].
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool isDark;

  const MoboCheckboxField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.isDark,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _MoboCheckbox(value: value, onChanged: onChanged),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.manrope(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: GoogleFonts.manrope(
                        fontSize: 12,
                        color: isDark ? Colors.grey[500] : Colors.grey[500],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Internal animated checkbox.
/// Animated square checkbox used by [MoboCheckboxField]; fills with the brand colour when checked and tints on hover.
class _MoboCheckbox extends StatefulWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _MoboCheckbox({
    required this.value,
    required this.onChanged,
  });

  @override
  State<_MoboCheckbox> createState() => _MoboCheckboxState();
}

class _MoboCheckboxState extends State<_MoboCheckbox> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final primary = ColorConstants.primaryRed;
    final isDisabled = widget.onChanged == null;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        onTap: isDisabled ? null : () => widget.onChanged!(!widget.value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeInOut,
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: primary,
              width: 2,
            ),
            color: widget.value
                ? primary
                : (_hovering
                    ? (isDark
                        ? primary.withValues(alpha: 0.15)
                        : primary.withValues(alpha: 0.1))
                    : Colors.transparent),
          ),
          child: widget.value
              ? Icon(
                  Icons.check_rounded,
                  size: 16,
                  color: Colors.white,
                )
              : null,
        ),
      ),
    );
  }
}
