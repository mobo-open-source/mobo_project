import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Section card wrapper used by all create/edit forms.
///
/// Renders a white/dark card with:
/// - Optional [icon] + [title] header row
/// - A thin divider
/// - [children] padded inside the card body
class MoboSectionCard extends StatelessWidget {
  final bool isDark;
  final String title;
  final List<Widget> children;
  /// Padding around [children]; a default is used when null.
  final EdgeInsets? contentPadding;
  /// Optional HugeIcons icon shown to the left of the title.
  final dynamic icon;
  /// Color of the icon. Defaults to the theme's primary color.
  final Color? iconColor;
  /// Optional widget at the right end of the header row.
  final Widget? trailing;

  const MoboSectionCard({
    super.key,
    required this.isDark,
    required this.title,
    required this.children,
    this.contentPadding,
    this.icon,
    this.iconColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.07),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.manrope(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
          ),
          Divider(
            height: 1,
            color: isDark ? Colors.grey[700] : Colors.grey[200],
          ),
          Padding(
            padding: contentPadding ?? const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}
