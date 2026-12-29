import 'package:hugeicons/hugeicons.dart';
import 'package:dropdown_search/dropdown_search.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/config/app_colors.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_dropdown_option_tile.dart';

/// Labeled single-select searchable dropdown in the app's design style.
///
/// Uses [DropdownSearch] for an inline popup with search:
/// - Label + optional red [isRequired] star
/// - Grey fill, no border when unfocused, red border when open/focused
/// - Popup: search box + items; the selected item is highlighted in the brand
///   colour with a faint wash and a check ([MoboDropdownOptionTile])
/// - Dark/light mode via [isDark]
/// - Optional [isLoading] spinner inside the field (e.g., while tasks load)
class MoboSearchDropdownField<T> extends StatelessWidget {
  final String label;
  final bool isRequired;
  /// Currently selected item, or null.
  final T? selectedItem;
  /// All selectable items.
  final List<T> items;
  /// Converts an item to the text shown in the field and list.
  final String Function(T) displayText;
  final ValueChanged<T?> onChanged;
  final String hintText;
  final bool isDark;
  /// Shows a spinner inside the field while items are being loaded.
  final bool isLoading;
  /// Hint text of the popup search box.
  final String searchHint;
  /// Whether the popup includes a search box.
  final bool showSearch;
  /// Equality used to match [selectedItem] against [items]; defaults to ==.
  final bool Function(T, T)? compareFn;

  const MoboSearchDropdownField({
    super.key,
    required this.label,
    required this.items,
    required this.displayText,
    required this.onChanged,
    required this.isDark,
    this.selectedItem,
    this.isRequired = false,
    this.hintText = 'Select...',
    this.isLoading = false,
    this.searchHint = 'Search...',
    this.showSearch = true,
    this.compareFn,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = AppColors.inputFill(isDark);
    final textColor = isDark ? Colors.white : Colors.black;
    final hintColor = isDark ? Colors.grey[600]! : Colors.grey[400]!;
    final iconColor = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    final popupBg = isDark ? AppColors.dialogDark : Colors.white;
    final searchFill = isDark ? AppColors.searchDark : const Color(0xFFF3F4F6);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildLabel(),
        const SizedBox(height: 8),
        DropdownSearch<T>(
          dropdownButtonProps: DropdownButtonProps(
            icon: HugeIcon(icon: HugeIcons.strokeRoundedArrowDown01, size: 18, color: iconColor),
          ),
          items: items,
          selectedItem: selectedItem,
          onChanged: onChanged,
          itemAsString: displayText,
          // Required once showSelectedItems is on (unless T is String).
          compareFn: compareFn ?? (a, b) => a == b,

          // ── Field display ──────────────────────────────────────────────────
          dropdownBuilder: (context, selected) {
            if (isLoading) {
              return Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Loading...',
                    style: GoogleFonts.manrope(
                      fontSize: 14,
                      color: hintColor,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              );
            }
            return Text(
              selected != null ? displayText(selected) : hintText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.manrope(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: selected == null ? hintColor : textColor,
                fontStyle:
                    selected == null ? FontStyle.italic : FontStyle.normal,
              ),
            );
          },

          // ── Field decoration ───────────────────────────────────────────────
          dropdownDecoratorProps: DropDownDecoratorProps(
            dropdownSearchDecoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              filled: true,
              fillColor: bgColor,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
              focusedBorder: const OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(12)),
                borderSide: BorderSide(
                  color: AppColors.primary,
                  width: 1.5,
                ),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),

          // ── Popup ──────────────────────────────────────────────────────────
          popupProps: PopupProps.menu(
            containerBuilder: (ctx, popupWidget) =>
                TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, -8 * (1 - value)),
                  child: Transform.scale(
                    scale: 0.96 + 0.04 * value,
                    alignment: Alignment.topCenter,
                    child: child,
                  ),
                ),
              ),
              child: popupWidget,
            ),
            // Without this dropdown_search reports every row as unselected,
            // so the selected option is never highlighted.
            showSelectedItems: true,
            showSearchBox: showSearch,
            searchFieldProps: TextFieldProps(
              style: GoogleFonts.manrope(fontSize: 14, color: textColor),
              decoration: InputDecoration(
                hintText: searchHint,
                hintStyle: GoogleFonts.manrope(
                  fontSize: 14,
                  color: hintColor,
                ),
                filled: true,
                fillColor: searchFill,
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: iconColor,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            menuProps: MenuProps(
              backgroundColor: popupBg,
              elevation: 4,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            // Dynamic height: search box ~68px + 8px pad + 52px per item.
            // When empty, reserve 160px so "No data found" has room to show.
            constraints: BoxConstraints(
              maxHeight: items.isEmpty
                  ? (showSearch ? 184.0 : 96.0)
                  : ((showSearch ? 68.0 : 8.0) +
                          8.0 +
                          items.length * 52.0)
                      .clamp(72.0, 320.0),
            ),
            emptyBuilder: (context, searchEntry) => Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                child: Text(
                  searchEntry.isNotEmpty
                      ? 'No results for "$searchEntry"'
                      : 'No data found',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.manrope(
                    fontSize: 13,
                    color: isDark ? Colors.grey[500] : Colors.grey[500],
                  ),
                ),
              ),
            ),
            itemBuilder: (context, item, isSelected) {
              final index = items.indexOf(item);
              final delay = (index < 0 ? 0 : index) * 30;
              return TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: Duration(milliseconds: 160 + delay),
                curve: Curves.easeOut,
                builder: (context, value, child) => Opacity(
                  opacity: value,
                  child: Transform.translate(
                    offset: Offset(0, 10 * (1 - value)),
                    child: child,
                  ),
                ),
                // Same row height as before (the popup's max height is sized
                // from it); only the selected state changes.
                child: MoboDropdownOptionTile(
                  title: displayText(item),
                  isSelected: isSelected,
                  isDark: isDark,
                  fontSize: 14,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildLabel() {
    return Text.rich(
      TextSpan(
        text: label,
        style: GoogleFonts.manrope(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: isDark ? Colors.white70 : const Color(0xFF7F7F7F),
        ),
        children: isRequired
            ? const [
                TextSpan(
                  text: ' *',
                  style: TextStyle(
                    color: AppColors.error,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ]
            : null,
      ),
    );
  }
}
