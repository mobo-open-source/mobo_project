import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../config/app_colors.dart';

/// A consistently styled list tile for standard user actions and settings.
///
/// Supports [icon], [title], [subtitle], and an optional [trailing] widget.
/// The [destructive] flag tints the icon and text red.
class ActionTile extends StatelessWidget {
  final String title;
  /// Secondary line shown under the title.
  final String subtitle;
  /// HugeIcons icon data for the leading icon.
  final List<List<dynamic>> icon;
  final VoidCallback? onTap;
  /// Replaces the default chevron at the end of the tile.
  final Widget? trailing;
  final bool destructive;

  const ActionTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.onTap,
    this.trailing,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color titleColor = destructive
        ? AppColors.primary
        : (isDark ? Colors.white : Colors.black87);
    final Color iconColor = destructive
        ? AppColors.primary
        : (isDark ? Colors.grey[400]! : Colors.black87);

    return ListTile(
      leading: HugeIcon(icon: icon, color: iconColor),
      title: Text(
        title,
        style: GoogleFonts.manrope(
          color: titleColor,
          fontWeight: destructive ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: GoogleFonts.manrope(
          fontSize: 13,
          color: isDark ? Colors.grey[400] : Colors.grey[600],
        ),
      ),
      trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    );
  }
}
