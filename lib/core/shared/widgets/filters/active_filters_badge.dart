import 'package:flutter/material.dart';

/// Active filter count badge for filter bars.
///
/// Sizes (from reference):
/// - Pill padding: horizontal 10, vertical 5 · borderRadius 20
/// - Border: Colors.black (light) / Colors.grey[400] (dark) · width 1 (default)
/// - Count text: fontSize 12, FontWeight.bold
/// - "Active" text: fontSize 12
/// - Gap between count and label: SizedBox(width: 5)
/// - No filters text: fontSize 12.5, Colors.grey[700], FontWeight.w500
class ActiveFiltersBadge extends StatelessWidget {
  /// Number of active filters. When 0 a plain 'No filters applied' text is shown instead of the pill.
  final int count;
  final bool isDark;

  const ActiveFiltersBadge({
    super.key,
    required this.count,
    required this.isDark,
    // kept for API compat
    ThemeData? theme,
    bool hasGroupBy = false,
  });

  @override
  Widget build(BuildContext context) {
    if (count == 0) {
      return Text(
        'No filters applied',
        style: TextStyle(
          fontSize: 12.5,
          color: Colors.grey[700],
          fontWeight: FontWeight.w500,
        ),
      );
    }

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
          Text(
            count.toString(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            'Active',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white : Colors.black,
            ),
          ),
        ],
      ),
    );
  }
}
