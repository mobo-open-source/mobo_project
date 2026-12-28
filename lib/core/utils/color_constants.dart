import 'package:flutter/material.dart';

import '../config/app_colors.dart';

/// Shorthand color constants used by widgets, with [primaryRed] resolving to the
/// brand color from [AppColors].
class ColorConstants {
  static const Color primaryRed = AppColors.primary;
  static const Color mainWhite = Colors.white;
  static const Color mainBlack = Colors.black;
  static const Color textFieldFillColor = Colors.white;
  static const Color mainGrey = Colors.grey;
  static const Color mainRed = Colors.red;
  static const Color black87 = Colors.black87;
  static Color backgroundWhite = Colors.white;
  static Color grey800 = const Color.fromARGB(250, 48, 48, 48);
  static Color grey900 = Colors.grey.shade900;
  static Color grey100 = Colors.grey.shade100;
  static Color grey300 = Colors.grey.withValues(alpha: .1);
}
