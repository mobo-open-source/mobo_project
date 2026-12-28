import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// Reusable pagination controls for paged lists.
///
/// Sizes (from reference):
/// - Pill: padding horizontal 10, vertical 5 · borderRadius 20 · fontSize 13
/// - Icons: HugeIcons strokeRoundedArrowLeft/Right01 · size 20
/// - Icon tap padding: vertical 8, horizontal 4
/// - Active icon color: isDark → white, light → grey[700]
/// - Disabled icon color: grey[400]
class PaginationControls extends StatelessWidget {
  /// Whether the previous-page arrow is enabled; otherwise it is shown dimmed.
  final bool canGoToPreviousPage;
  /// Whether the next-page arrow is enabled; otherwise it is shown dimmed.
  final bool canGoToNextPage;
  final VoidCallback onPreviousPage;
  final VoidCallback onNextPage;
  /// Text shown in the counter pill, for example the visible record range.
  final String paginationText;
  final bool isDark;

  const PaginationControls({
    super.key,
    required this.canGoToPreviousPage,
    required this.canGoToNextPage,
    required this.onPreviousPage,
    required this.onNextPage,
    required this.paginationText,
    required this.isDark,
    // theme param kept for API compat but unused — derived from isDark
    ThemeData? theme,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Record count pill ──────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isDark ? Colors.grey[800] : Colors.grey[100],
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? Colors.grey[600]! : Colors.grey[300]!,
              width: 1,
            ),
          ),
          child: Text(
            paginationText,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ),

        // ── Prev arrow ────────────────────────────────────────────────────
        InkWell(
          onTap: canGoToPreviousPage ? onPreviousPage : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              size: 20,
              color: canGoToPreviousPage
                  ? (isDark ? Colors.white : Colors.grey[700]!)
                  : Colors.grey[400]!,
            ),
          ),
        ),

        // ── Next arrow ────────────────────────────────────────────────────
        InkWell(
          onTap: canGoToNextPage ? onNextPage : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowRight01,
              size: 20,
              color: canGoToNextPage
                  ? (isDark ? Colors.white : Colors.grey[700]!)
                  : Colors.grey[400]!,
            ),
          ),
        ),
      ],
    );
  }
}
