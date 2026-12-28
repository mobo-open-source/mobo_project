import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds the light/dark theme choice and persists it in [SharedPreferences]
/// (`dark_mode`). The saved value is loaded when the provider is created.
class ThemeProvider extends ChangeNotifier {
  bool _isDarkMode = false;

  /// Whether dark mode is active.
  bool get isDarkMode => _isDarkMode;
  /// The [ThemeMode] to give to `MaterialApp`; always light or dark, never system.
  ThemeMode get themeMode => _isDarkMode ? ThemeMode.dark : ThemeMode.light;

  ThemeProvider() {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool('dark_mode') ?? false;
    notifyListeners();
  }

  /// Flips between light and dark mode and saves the choice.
  Future<void> toggleTheme() async {
    _isDarkMode = !_isDarkMode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode', _isDarkMode);
    notifyListeners();
  }

  /// Sets dark mode on or off and saves the choice.
  Future<void> setDarkMode(bool isDark) async {
    _isDarkMode = isDark;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark_mode', _isDarkMode);
    notifyListeners();
  }
}
