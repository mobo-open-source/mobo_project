import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class DoubleTapTextFormField extends StatelessWidget {
  final TextEditingController controller;
  final String hintText;
  final bool isDark;
  final int maxLines;
  final String? Function(String?)? validator;
  final InputDecoration? decoration;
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
