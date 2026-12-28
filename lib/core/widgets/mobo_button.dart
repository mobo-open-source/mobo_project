import 'package:mobo_project/core/shared/widgets/loaders/loading_widget.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import '../utils/color_constants.dart';

/// Mobo design-system button. Use this everywhere instead of bare
/// ElevatedButton / OutlinedButton / TextButton so visuals stay consistent
/// (background, border, text colour, radius, height) across the app.
///
/// Variants:
///   * MoboButton.primary  — solid primaryRed background, white text.
///   * MoboButton.secondary — primaryRed outline + primaryRed text on
///     transparent (light) / dark-card (dark) background.
///   * MoboButton.danger    — solid red background for destructive actions.
class MoboButton extends StatelessWidget {
  /// Button text.
  final String label;
  /// Tap handler. A null value (or [isLoading]) renders the button disabled.
  final VoidCallback? onPressed;
  /// Optional HugeIcons icon data shown before the label.
  final List<List<dynamic>>? leadingIcon;
  /// Replaces the content with a loading indicator and disables the button.
  final bool isLoading;

  /// Text shown next to the spinner while [isLoading] (e.g. "Saving…",
  /// "Deleting…"). Defaults to [label], so callers that already swap their
  /// label while saving ("Saving...", "Logging...") get it shown as is.
  final String? loadingLabel;
  /// When true the button stretches to the available width, otherwise it wraps its content.
  final bool fullWidth;
  final _MoboButtonVariant _variant;

  /// Solid brand-coloured button.
  const MoboButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.isLoading = false,
    this.loadingLabel,
    this.fullWidth = true,
  }) : _variant = _MoboButtonVariant.primary;

  /// Outlined button for secondary actions.
  const MoboButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.isLoading = false,
    this.loadingLabel,
    this.fullWidth = true,
  }) : _variant = _MoboButtonVariant.secondary;

  /// Solid red button for destructive actions.
  const MoboButton.danger({
    super.key,
    required this.label,
    required this.onPressed,
    this.leadingIcon,
    this.isLoading = false,
    this.loadingLabel,
    this.fullWidth = true,
  }) : _variant = _MoboButtonVariant.danger;

  bool get _disabled => onPressed == null || isLoading;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = _resolve(isDark);

    final child = isLoading
        ? Row(
            mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LoadingWidget(
                color: colors.foreground,
                size: 22,
                variant: LoadingVariant.staggeredDots,
              ),
              if ((loadingLabel ?? label).isNotEmpty) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    loadingLabel ?? label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.foreground,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ],
            ],
          )
        : Row(
            mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leadingIcon != null) ...[
                HugeIcon(icon: leadingIcon!, size: 20, color: colors.foreground),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.foreground,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ],
          );

    final button = ElevatedButton(
      onPressed: _disabled ? null : onPressed,
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: colors.background,
        foregroundColor: colors.foreground,
        // While saving keep the button's own (Mobo) colour; the spinner +
        // label are on top and it is still untappable. A plainly disabled
        // button (not loading) uses the greyed-out look.
        disabledBackgroundColor:
            isLoading ? colors.background : colors.disabledBackground,
        disabledForegroundColor:
            isLoading ? colors.foreground : colors.disabledForeground,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        minimumSize: const Size(0, 52),
        side: colors.border == null
            ? BorderSide.none
            : BorderSide(color: colors.border!, width: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: child,
    );

    return fullWidth ? SizedBox(width: double.infinity, child: button) : button;
  }

  _MoboButtonColors _resolve(bool isDark) {
    switch (_variant) {
      case _MoboButtonVariant.primary:
        return _MoboButtonColors(
          background: ColorConstants.primaryRed,
          foreground: Colors.white,
          disabledBackground:
          isDark ? Colors.grey[800]! : const Color(0xFFBEBEBE),
          disabledForeground: isDark ? Colors.grey[600]! : Colors.grey[500]!,
        );
      case _MoboButtonVariant.secondary:
        return _MoboButtonColors(
          background: isDark ? Colors.grey[850]! : Colors.transparent,
          foreground: ColorConstants.primaryRed,
          border: ColorConstants.primaryRed,
          disabledBackground: isDark ? Colors.grey[900]! : Colors.grey[100]!,
          disabledForeground: isDark ? Colors.grey[700]! : Colors.grey[400]!,
        );
      case _MoboButtonVariant.danger:
        return _MoboButtonColors(
          background: const Color(0xFFD32F2F),
          foreground: Colors.white,
          disabledBackground: isDark ? Colors.grey[800]! : Colors.grey[300]!,
          disabledForeground: isDark ? Colors.grey[600]! : Colors.grey[500]!,
        );
    }
  }
}

/// Visual variant of a [MoboButton].
enum _MoboButtonVariant { primary, secondary, danger }

/// Resolved background, foreground, border and disabled colours for a [MoboButton].
class _MoboButtonColors {
  final Color background;
  final Color foreground;
  final Color? border;
  final Color disabledBackground;
  final Color disabledForeground;

  _MoboButtonColors({
    required this.background,
    required this.foreground,
    this.border,
    required this.disabledBackground,
    required this.disabledForeground,
  });
}
