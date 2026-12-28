import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// Selects which artwork [EmptyStateIllustration] draws.
enum EmptyStateKind {
  /// Card with a thumbnail and three short text lines (a task row).
  tasks,

  /// A portrait document page with a heading, paragraph lines and a pen badge.
  description,
}

/// Soft empty-state illustration with layered, shadowed cards: a task-row card
/// for [EmptyStateKind.tasks], a document page for [EmptyStateKind.description].
/// Scales to the width it is given (up to [maxWidth]).
class EmptyStateIllustration extends StatelessWidget {
  final EmptyStateKind kind;
  /// HugeIcons icon data drawn as a small badge inside the artwork.
  final List<List<dynamic>> icon;
  /// Upper bound for the illustration width; the width is 30% of the available width, clamped between 80 and this value.
  final double maxWidth;

  const EmptyStateIllustration({
    super.key,
    required this.kind,
    required this.icon,
    this.maxWidth = 110,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final avail = constraints.hasBoundedWidth
          ? constraints.maxWidth
          : MediaQuery.of(context).size.width;
      final w = (avail * 0.3).clamp(80.0, maxWidth);
      return _Art(kind: kind, icon: icon, w: w);
    });
  }
}

/// Paints the layered-card artwork for [EmptyStateIllustration] at a given width [w].
class _Art extends StatelessWidget {
  final EmptyStateKind kind;
  final List<List<dynamic>> icon;
  final double w;

  const _Art({required this.kind, required this.icon, required this.w});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final card = isDark ? const Color(0xFF3A3A3A) : Colors.white;
    final block = isDark ? const Color(0xFF4A4A4A) : const Color(0xFFEDEDED);
    final line = isDark ? const Color(0xFF505050) : const Color(0xFFE4E4E4);
    final iconColor = isDark ? Colors.grey[500]! : Colors.grey[400]!;
    final shadow = [
      BoxShadow(
        color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.14),
        blurRadius: w * 0.09,
        offset: Offset(0, w * 0.03),
      ),
    ];
    final h = w * 0.72;
    final cardW = w * 0.8;
    final cardH = h * 0.5;

    Widget bar(double widthFactor, [double? height]) {
      final bh = height ?? w * 0.032;
      return FractionallySizedBox(
        widthFactor: widthFactor,
        alignment: Alignment.centerLeft,
        child: Container(
          height: bh,
          decoration: BoxDecoration(
            color: line,
            borderRadius: BorderRadius.circular(w),
          ),
        ),
      );
    }

    if (kind == EmptyStateKind.description) {
      // Spiral notepad with a tilted sticky note behind it.
      final padW = w * 0.5;
      final padH = h * 0.92;
      final ring = Container(
        width: w * 0.035,
        height: w * 0.07,
        decoration: BoxDecoration(
          color: iconColor,
          borderRadius: BorderRadius.circular(w),
        ),
      );
      return SizedBox(
        width: w,
        height: h,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Sticky note, tilted, peeking out on the right.
            Positioned(
              right: w * 0.08,
              top: h * 0.12,
              child: Transform.rotate(
                angle: 0.2,
                child: Container(
                  width: w * 0.3,
                  height: w * 0.3,
                  decoration: BoxDecoration(
                    color: block,
                    borderRadius: BorderRadius.circular(w * 0.03),
                    boxShadow: shadow,
                  ),
                  child: Center(
                    child: HugeIcon(
                      icon: icon,
                      size: w * 0.14,
                      color: iconColor,
                    ),
                  ),
                ),
              ),
            ),
            // Notepad.
            Positioned(
              left: w * 0.12,
              child: Container(
                width: padW,
                height: padH,
                padding: EdgeInsets.fromLTRB(
                    w * 0.06, w * 0.09, w * 0.06, w * 0.05),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(w * 0.04),
                  border: Border.all(color: line.withValues(alpha: 0.6)),
                  boxShadow: shadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    bar(0.5, w * 0.04),
                    SizedBox(height: w * 0.05),
                    bar(1),
                    SizedBox(height: w * 0.035),
                    bar(1),
                    SizedBox(height: w * 0.035),
                    bar(0.75),
                  ],
                ),
              ),
            ),
            // Binding rings across the top edge of the pad.
            Positioned(
              left: w * 0.12,
              top: h * 0.04,
              width: padW,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [ring, ring, ring],
              ),
            ),
          ],
        ),
      );
    }

    final bars = [bar(0.62), bar(1), bar(0.5)];
    return SizedBox(
      width: w,
      height: h,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Page peeking out behind: slightly narrower and offset upward.
          Positioned(
            top: h * 0.14,
            child: Container(
              width: cardW * 0.9,
              height: cardH,
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(w * 0.04),
                border: Border.all(color: line.withValues(alpha: 0.6)),
                boxShadow: shadow,
              ),
            ),
          ),
          // Front card.
          Positioned(
            top: h * 0.26,
            child: Container(
              width: cardW,
              height: cardH * 1.15,
              padding: EdgeInsets.all(w * 0.05),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(w * 0.04),
                border: Border.all(color: line.withValues(alpha: 0.6)),
                boxShadow: shadow,
              ),
              child: Row(
                children: [
                  Container(
                    width: w * 0.2,
                    height: w * 0.2,
                    decoration: BoxDecoration(
                      color: block,
                      borderRadius: BorderRadius.circular(w * 0.03),
                    ),
                  ),
                  SizedBox(width: w * 0.05),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < bars.length; i++) ...[
                          if (i > 0) SizedBox(height: w * 0.03),
                          bars[i],
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
