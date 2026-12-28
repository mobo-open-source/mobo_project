import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

/// Mobo design-system back button. Use as the `leading` of an AppBar so
/// every screen pops with the same arrow style (HugeIcons stroke arrow,
/// adapts to light/dark via AppBar foreground colour). Falls back to
/// `Navigator.maybePop` for safety on the root route.
class MoboBackButton extends StatelessWidget {
  /// Overrides the default behaviour of popping the current route.
  final VoidCallback? onPressed;

  const MoboBackButton({super.key, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      padding: const EdgeInsets.only(left: 12, right: 0),
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      icon: HugeIcon(
        icon: HugeIcons.strokeRoundedArrowLeft01,
        size: 24,
        color: isDark ? Colors.white : Colors.black,
      ),
      onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
    );
  }
}
