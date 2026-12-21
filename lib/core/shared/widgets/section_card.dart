import 'package:flutter/material.dart';

/// Rounded card with a title header row (and optional trailing widget) above a list of child widgets.
class SectionCard extends StatelessWidget {
  final String title;
  /// HugeIcons icon data for the section. Not currently rendered by this widget.
  final List<List<dynamic>> icon;
  final List<Widget> children;
  /// Optional widget shown at the right end of the title row.
  final Widget? headerTrailing;

  const SectionCard({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.headerTrailing,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? Colors.grey[850]! : Colors.white;
    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withOpacity(0.05)
                : Colors.black.withOpacity(0.05),
            blurRadius: 16,
            spreadRadius: 2,
            offset: const Offset(0, 6),
          ),
        ],
      ),

      // Transparent Material so child ListTiles paint their ink above the
      // card's decoration instead of being hidden by it.
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  if (headerTrailing != null) ...[headerTrailing!],
                ],
              ),
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}
