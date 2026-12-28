import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/config/app_colors.dart';

/// Labeled text field with a filled, rounded style, an optional required marker and a primary-coloured focus ring.
class CustomTextField extends StatelessWidget {
  final TextEditingController controller;
  final String labelText;
  final String? hintText;
  final String? Function(String?)? validator;
  final bool isDark;
  /// Whether to draw a divider-coloured outline when not focused (transparent otherwise).
  final bool showBorder;
  final TextInputType? keyboardType;
  final int? maxLines;
  /// Widget shown at the trailing end of the input.
  final Widget? suffixIcon;
  final ValueChanged<String>? onChanged;
  /// Appends a red asterisk to the label.
  final bool isRequired;

  const CustomTextField({
    required this.controller,
    required this.labelText,
    this.hintText,
    this.validator,
    this.isDark = false,
    this.showBorder = false,
    this.keyboardType,
    this.maxLines = 1,
    this.suffixIcon,
    this.onChanged,
    this.isRequired = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final family = GoogleFonts.manrope().fontFamily;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: labelText,
            style: TextStyle(
              fontFamily: family,
              fontWeight: FontWeight.w400,
              color: isDark ? Colors.white70 : AppColors.textHint,
            ),
            children: isRequired
                ? const [TextSpan(text: ' *', style: TextStyle(color: AppColors.error))]
                : null,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          style: TextStyle(
            fontFamily: family,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : AppColors.textPrimary,
          ),
          controller: controller,
          onChanged: onChanged,
          keyboardType: keyboardType ?? TextInputType.text,
          maxLines: maxLines,
          decoration: InputDecoration(
            hintText: hintText,
            hintStyle: TextStyle(
              fontFamily: family,
              fontWeight: FontWeight.w400,
              color: isDark ? Colors.white38 : AppColors.textHint,
              fontStyle: FontStyle.italic,
              fontSize: 14,
            ),
            prefixText: '',
            suffixIcon: suffixIcon,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: showBorder
                    ? (isDark ? AppColors.dividerDark : AppColors.dividerLight)
                    : Colors.transparent,
                width: 1,
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: showBorder
                    ? (isDark ? AppColors.dividerDark : AppColors.dividerLight)
                    : Colors.transparent,
                width: 1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
            ),
            filled: true,
            fillColor: AppColors.inputFill(isDark),
          ),
          validator: validator,
        ),
      ],
    );
  }
}
