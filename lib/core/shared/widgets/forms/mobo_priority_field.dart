import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Star priority widget shared by forms and cards.
///
/// - With [onChanged] it is interactive: tapping star N selects N, tapping the
///   currently selected top star clears the priority (0).
/// - Without [onChanged] it renders read-only stars only (no [label]), e.g.
///   for kanban tiles — use a smaller [starSize] and [spacing] there.
/// - When [label] is given, it is shown on the left and the stars on the right.
class MoboPriorityField extends StatelessWidget {
  /// Current priority: the number of filled stars (0 to [maxStars]).
  final int value;
  /// Called with the new priority on tap. Stars are read-only when null.
  final ValueChanged<int>? onChanged;
  /// Optional text shown on the left of the stars.
  final String? label;
  final bool isDark;
  /// Number of stars shown.
  final int maxStars;
  final double starSize;
  final double spacing;
  final Color activeColor;
  final Color? inactiveColor;

  const MoboPriorityField({
    super.key,
    required this.value,
    this.onChanged,
    this.label,
    this.isDark = false,
    this.maxStars = 3,
    this.starSize = 28,
    this.spacing = 6,
    this.activeColor = Colors.amber,
    this.inactiveColor,
  });

  Widget _stars() {
    final inactive = inactiveColor ?? Colors.grey[400]!;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(maxStars, (index) {
        final filled = index < value;
        final star = Padding(
          padding: EdgeInsets.symmetric(horizontal: spacing / 2),
          child: Icon(
            filled ? Icons.star_rounded : Icons.star_outline_rounded,
            size: starSize,
            color: filled ? activeColor : inactive,
          ),
        );
        if (onChanged == null) return star;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged!(value == index + 1 ? 0 : index + 1),
          child: star,
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (label == null) return _stars();
    return Row(
      children: [
        Text(
          label!,
          style: GoogleFonts.manrope(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white70 : Colors.grey[700],
          ),
        ),
        const Spacer(),
        _stars(),
      ],
    );
  }
}
