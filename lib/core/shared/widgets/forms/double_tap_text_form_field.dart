import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Themed [TextFormField] wrapper with default Manrope text and hint styles. Despite the name it
/// contains no double-tap handling of its own.
class DoubleTapTextFormField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final bool isDark;
  final int maxLines;
  final String? Function(String?)? validator;
  /// Base decoration; [hintText] and a default hint style are applied on top of it.
  final InputDecoration? decoration;
  /// Overrides the default input text style.
  final TextStyle? style;
  final TextInputType? keyboardType;

  const DoubleTapTextFormField({
    super.key,
    required this.controller,
    required this.hintText,
    required this.isDark,
    this.maxLines = 1,
    this.validator,
    this.decoration,
    this.style,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: style ??
          GoogleFonts.manrope(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : Colors.black,
          ),
      decoration: (decoration ?? const InputDecoration()).copyWith(
        hintText: hintText,
        hintStyle: decoration?.hintStyle ??
            GoogleFonts.manrope(
              fontSize: 14,
              color: Colors.grey[500],
            ),
      ),
      validator: validator,
    );
  }
}
