import 'package:hugeicons/hugeicons.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/config/app_colors.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_dropdown_option_tile.dart';

/// Labeled single-select dropdown for string values with a themed filled style and an optional required marker.
class CustomDropdownField extends StatelessWidget {
  final String? value;
  final String labelText;
  final String? hintText;
  final ValueChanged<String?>? onChanged;
  final String? Function(String?)? validator;
  final bool isDark;
  /// Entries shown in the menu.
  final List<DropdownMenuItem<String>> items;
  /// Whether to draw a divider-coloured outline around the field (transparent otherwise).
  final bool showBorder;
  /// Appends a red asterisk to the label.
  final bool isRequired;

  const CustomDropdownField({
    required this.value,
    required this.labelText,
    required this.onChanged,
    this.validator,
    required this.items,
    this.hintText,
    this.isDark = false,
    this.showBorder = false,
    this.isRequired = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: labelText,
            style: TextStyle(
              fontFamily: GoogleFonts.manrope(
                fontWeight: FontWeight.w400,
              ).fontFamily,
              color: isDark ? Colors.white70 : const Color(0xff7F7F7F),
            ),
            children: isRequired
                ? const [TextSpan(text: ' *', style: TextStyle(color: AppColors.error))]
                : null,
          ),
        ),
        const SizedBox(height: 8),
        // The picked option is highlighted in the menu in the brand colour; the
        // closed field keeps showing it as plain text (selectedItemBuilder).
        MoboDropdownMenu.coreDropdown(
          context,
          child: DropdownButtonFormField<String>(
          icon: HugeIcon(icon: HugeIcons.strokeRoundedArrowDown01, size: 18, color: isDark ? Colors.grey[400]! : Colors.grey[600]!),
          initialValue: value,
          isExpanded: true,
          selectedItemBuilder: (_) => items.map((i) => i.child).toList(),
          hint: hintText != null
              ? Text(
                  hintText!,
                  style: TextStyle(
                    fontFamily: GoogleFonts.manrope(
                      fontWeight: FontWeight.w400,
                    ).fontFamily,
                    color: isDark ? Colors.white54 : Colors.grey[600],
                    fontStyle: FontStyle.italic,
                  ),
                  overflow: TextOverflow.ellipsis,
                )
              : null,
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: AppColors.primary,
                width: 1.5,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            filled: true,
            fillColor: isDark
                ? AppColors.searchDark
                : const Color(0xffF8FAFB),
            labelStyle: TextStyle(
              fontFamily: GoogleFonts.manrope(
                fontWeight: FontWeight.w400,
              ).fontFamily,
              color: isDark ? Colors.white70 : const Color(0xff7F7F7F),
            ),
          ),
          style: TextStyle(
            fontFamily: GoogleFonts.manrope(
              fontWeight: FontWeight.w600,
            ).fontFamily,
            color: isDark ? Colors.white70 : const Color(0xff000000),
          ),
          dropdownColor: isDark ? AppColors.searchDark : Colors.white,
          items: MoboDropdownMenu.highlightSelected(items, value),
          onChanged: onChanged,
          validator: validator,
          ),
        ),
      ],
    );
  }
}
