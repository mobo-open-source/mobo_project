import 'dart:io' show Platform;
import 'package:flutter/services.dart';

/// Centralized haptic feedback helpers.
/// Keeps usage consistent across the app and makes it easy to adjust per-platform.
class HapticsService {
  HapticsService._();

  /// Light tick for selection changes (pickers, toggles, chips).
  static Future<void> selection() async {
    // Subtle feedback for UI selections
    await HapticFeedback.selectionClick();
  }

  /// Light impact feedback.
  static Future<void> light() async {
    await HapticFeedback.lightImpact();
  }

  /// Medium impact feedback.
  static Future<void> medium() async {
    await HapticFeedback.mediumImpact();
  }

  /// Heavy impact feedback.
  static Future<void> heavy() async {
    await HapticFeedback.heavyImpact();
  }

  /// Success feedback: a medium impact followed 30 ms later by a selection click.
  static Future<void> success() async {
    // Try to emulate success feedback. iOS has distinct patterns, Android limited.
    // Do a medium impact followed by a light click for a pleasant success feel.
    await HapticFeedback.mediumImpact();
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await HapticFeedback.selectionClick();
  }

  /// Warning feedback (a light impact).
  static Future<void> warning() async {
    await HapticFeedback.lightImpact();
  }

  /// Error feedback (a heavy impact).
  static Future<void> error() async {
    // Slightly stronger feedback for errors
    await HapticFeedback.heavyImpact();
  }

  /// Convenience wrapper to respect platforms where haptics are undesirable.
  /// Currently returns true for mobile platforms. Extend this if needed.
  static bool get isSupported => Platform.isAndroid || Platform.isIOS;
}
