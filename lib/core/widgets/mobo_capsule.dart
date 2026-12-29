import 'package:flutter/material.dart';

/// Selectable rounded 'capsule' chip (38px high) used for quick filters and tab-like choices.
/// The selected state is inverted (black on light, white on dark); it shrinks its font and padding on screens narrower than 360dp.
class MoboCapsule extends StatelessWidget {
  /// Text shown in the chip.
  final String label;
  /// Whether the chip is currently selected.
  final bool isSelected;
  /// Called when the chip is tapped.
  final VoidCallback onTap;

  const MoboCapsule({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenWidth = MediaQuery.of(context).size.width;
    // Slightly smaller font/padding on very small phones (<360dp)
    final fontSize = screenWidth < 360 ? 12.0 : 14.0;
    final hPad = screenWidth < 360 ? 10.0 : 16.0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 38,
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(horizontal: hPad),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? Colors.white : Colors.black)
              : (isDark ? Colors.grey[900] : Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? (isDark ? Colors.white : Colors.black)
                : (isDark ? Colors.grey[700]! : Colors.grey[200]!),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            // Fix: dark mode unselected was black87 (invisible on dark bg)
            color: isSelected
                ? (isDark ? Colors.black : Colors.white)
                : (isDark ? Colors.white70 : Colors.black87),
            fontSize: fontSize,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
