import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobo_project/base_app/core/theme/theme_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('ThemeProvider', () {
    test('initial state defaults to light mode', () {
      final provider = ThemeProvider();
      // Before _loadTheme completes, isDarkMode should be false
      expect(provider.isDarkMode, false);
      expect(provider.themeMode, ThemeMode.light);
    });

    test('toggleTheme flips dark mode', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = ThemeProvider();
      // Wait for _loadTheme to complete
      await Future.delayed(const Duration(milliseconds: 100));

      expect(provider.isDarkMode, false);

      await provider.toggleTheme();
      expect(provider.isDarkMode, true);
      expect(provider.themeMode, ThemeMode.dark);

      await provider.toggleTheme();
      expect(provider.isDarkMode, false);
      expect(provider.themeMode, ThemeMode.light);
    });

    test('setDarkMode(true) sets dark mode and persists', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = ThemeProvider();
      await Future.delayed(const Duration(milliseconds: 100));

      await provider.setDarkMode(true);
      expect(provider.isDarkMode, true);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('dark_mode'), true);
    });

    test('setDarkMode(false) sets light mode and persists', () async {
      SharedPreferences.setMockInitialValues({'dark_mode': true});
      final provider = ThemeProvider();
      await Future.delayed(const Duration(milliseconds: 100));

      await provider.setDarkMode(false);
      expect(provider.isDarkMode, false);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('dark_mode'), false);
    });

    test('loads saved dark mode preference on construction', () async {
      SharedPreferences.setMockInitialValues({'dark_mode': true});
      final provider = ThemeProvider();
      // Wait for the async _loadTheme to complete
      await Future.delayed(const Duration(milliseconds: 100));

      expect(provider.isDarkMode, true);
      expect(provider.themeMode, ThemeMode.dark);
    });
  });
}
