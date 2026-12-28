import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// GroupBy indicator pill — outlined to match [ActiveFiltersBadge] exactly
/// (transparent bg, themed border), so the two badges read as one visual
/// family instead of one being a solid-filled pill next to an outlined one.
///
/// Sizes (matching [ActiveFiltersBadge]):
/// - Padding: horizontal 10, vertical 5 · borderRadius 20
/// - Border: Colors.black (light) / Colors.grey[400] (dark) · width 1 (default)
/// - Icon: HugeIcons.strokeRoundedLayer · size 14 · color black/white by theme
/// - Label: fontSize 12, FontWeight.w500, color black/white by theme
/// - Gap between icon and label: SizedBox(width: 5)
/// - Label maxWidth: 90 with ellipsis overflow
class GroupByPill extends StatelessWidget {
  /// Name of the active group-by field.
  final String label;
  final bool isDark;

  const GroupByPill({super.key, required this.label, this.isDark = false});

  @override
  Widget build(BuildContext context) {
    final color = isDark ? Colors.white : Colors.black;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.transparent,
        border: Border.all(
          color: isDark ? Colors.grey[400]! : Colors.black,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HugeIcon(
            icon: HugeIcons.strokeRoundedLayer,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 90),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: color,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
