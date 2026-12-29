import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/config/app_colors.dart';

/// One option row inside a dropdown or search list. The selected option reads
/// in the brand colour with a faint primary wash and a trailing check — the
/// shared "selected" look every dropdown popup in the app uses (see
/// [MoboDropdownMenu] for the dropdown packages that build their own rows).
class MoboDropdownOptionTile extends StatelessWidget {
  final String title;
  final String? subtitle;

  /// Leading avatar/thumbnail.
  final Widget? leading;

  /// Right-hand content that belongs to the option; the selected check is
  /// shown after it.
  final Widget? trailing;

  /// Whether this option is the current selection.
  final bool isSelected;
  final VoidCallback? onTap;

  /// Overrides the ambient theme for popups that are always light (or dark).
  final bool? isDark;

  /// Defaults suit a standard list; a list that sizes its popup from a fixed row
  /// height passes its own.
  final EdgeInsetsGeometry padding;
  final double fontSize;

  const MoboDropdownOptionTile({
    super.key,
    required this.title,
    this.onTap,
    this.subtitle,
    this.leading,
    this.trailing,
    this.isSelected = false,
    this.isDark,
    this.padding = const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    this.fontSize = 15,
  });

  @override
  Widget build(BuildContext context) {
    final dark = isDark ?? Theme.of(context).brightness == Brightness.dark;

    final row = Container(
      color: isSelected ? MoboDropdownMenu.selectedWash : Colors.transparent,
      padding: padding,
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: GoogleFonts.manrope(
                    fontSize: fontSize,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                    color: isSelected
                        ? AppColors.primary
                        : (dark ? Colors.white : Colors.black87),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: GoogleFonts.manrope(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: dark ? Colors.grey[400] : Colors.grey[600],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          if (isSelected) ...[
            const SizedBox(width: 8),
            const Icon(Icons.check, size: 18, color: AppColors.primary),
          ],
        ],
      ),
    );

    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

/// Selected-row highlighting for the dropdown packages whose rows are built by
/// the caller (`dropdown_button2` and Flutter's own `DropdownButton`), so they
/// match [MoboDropdownOptionTile]: brand-coloured semibold text, a faint
/// primary wash and a trailing check.
class MoboDropdownMenu {
  const MoboDropdownMenu._();

  /// Faint brand wash behind the selected option.
  static Color get selectedWash => AppColors.primary.withValues(alpha: 0.06);

  // ── dropdown_button2 ──────────────────────────────────────────────────────

  /// Pass as `menuItemStyleData` on a `DropdownButton2` /
  /// `DropdownButtonFormField2`. Only the selected row changes; sizing and
  /// padding stay at the package defaults. The closed field is untouched.
  static const MenuItemStyleData itemStyle = MenuItemStyleData(
    selectedMenuItemBuilder: _selectedRow,
  );

  /// Same, without the trailing check — for menus only as wide as a short
  /// label (the `http://`/`https://` picker, the Kanban/List switcher), where
  /// a check would squeeze the text.
  static const MenuItemStyleData compactItemStyle = MenuItemStyleData(
    selectedMenuItemBuilder: _selectedRowCompact,
  );

  static Widget _selectedRow(BuildContext context, Widget child) {
    // `child` is the already-padded row, so the wash runs edge to edge.
    return Container(
      color: selectedWash,
      child: Row(
        children: [
          Expanded(child: _brandTinted(child)),
          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: Icon(Icons.check, size: 18, color: AppColors.primary),
          ),
        ],
      ),
    );
  }

  static Widget _selectedRowCompact(BuildContext context, Widget child) {
    return Container(color: selectedWash, child: _brandTinted(child));
  }

  // ── Flutter's own DropdownButton / DropdownButtonFormField ───────────────

  /// Wraps a core `DropdownButton`/`DropdownButtonFormField` so the row Flutter
  /// already tints as selected (it paints the theme's `focusColor`) uses the
  /// brand wash instead of grey. Pair with [highlightSelected].
  static Widget coreDropdown(BuildContext context, {required Widget child}) {
    return Theme(
      data: Theme.of(context).copyWith(focusColor: selectedWash),
      child: child,
    );
  }

  /// Returns [items] with the one matching [selected] restyled as the selected
  /// option. A null [selected] highlights nothing, so a "Select…" placeholder
  /// item (value null) is never shown as chosen.
  ///
  /// The closed button shows the selected item's child too, so give the
  /// dropdown a `selectedItemBuilder` returning the original children, or the
  /// closed field would pick up the highlight.
  ///
  /// Pass `showCheck: false` for a menu only as wide as a short label.
  static List<DropdownMenuItem<T>> highlightSelected<T>(
    List<DropdownMenuItem<T>> items,
    T? selected, {
    bool showCheck = true,
  }) {
    if (selected == null) return items;
    return [
      for (final item in items)
        item.value == selected
            ? DropdownMenuItem<T>(
                value: item.value,
                enabled: item.enabled,
                onTap: item.onTap,
                alignment: item.alignment,
                child: showCheck
                    ? Row(
                        children: [
                          Expanded(child: _brandTinted(item.child)),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.check,
                            size: 18,
                            color: AppColors.primary,
                          ),
                        ],
                      )
                    : _brandTinted(item.child),
              )
            : item,
    ];
  }

  /// Rows are styled by their callers with explicit text colours, which a
  /// `DefaultTextStyle` cannot override — so the row's glyphs are tinted
  /// instead. Only painted pixels change (the wash sits outside this).
  static Widget _brandTinted(Widget child) {
    return DefaultTextStyle.merge(
      style: const TextStyle(fontWeight: FontWeight.w600),
      child: ColorFiltered(
        colorFilter: const ColorFilter.mode(
          AppColors.primary,
          BlendMode.srcATop,
        ),
        child: child,
      ),
    );
  }
}
