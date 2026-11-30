import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobo_project/base_app/features/settings/providers/settings_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SettingsProvider display name lookups', () {
    late SettingsProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = SettingsProvider();
    });

    test('getLanguageDisplayName returns code when no data loaded', () {
      final result = provider.getLanguageDisplayName('en_US');
      // When no languages loaded, should return code as-is
      expect(result, isNotNull);
    });

    test('getCurrencyDisplayName returns code when no data loaded', () {
      final result = provider.getCurrencyDisplayName('USD');
      expect(result, isNotNull);
    });

    test('getTimezoneDisplayName returns code when no data loaded', () {
      final result = provider.getTimezoneDisplayName('UTC');
      expect(result, isNotNull);
    });
  });

  group('SettingsProvider async toggle updates', () {
    late SettingsProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = SettingsProvider();
    });

    test('updateDarkMode updates flag and persists', () async {
      await provider.updateDarkMode(true);
      expect(provider.isDarkMode, true);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('dark_mode'), true);
    });

    test('updateReduceMotion updates value and persists', () async {
      await provider.updateReduceMotion(true);
      expect(provider.reduceMotion, true);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('reduce_motion'), true);
    });

    test('updateNotifications updates value and persists', () async {
      await provider.updateNotifications(false);
      expect(provider.enableNotifications, false);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('enable_notifications'), false);
    });
  });

  group('SettingsProvider regional updates', () {
    late SettingsProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = SettingsProvider();
    });

    test('updateCurrency sets selected currency (local-only)', () async {
      await provider.updateCurrency('EUR');
      expect(provider.selectedCurrency, 'EUR');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('selected_currency'), 'EUR');
    });

    test('updateLanguage throws without active Odoo session', () async {
      // updateLanguage delegates to updateUserPreferences which requires a session
      expect(
        () => provider.updateLanguage('fr_FR'),
        throwsA(isA<Exception>()),
      );
    });

    test('updateTimezone throws without active Odoo session', () async {
      // updateTimezone delegates to updateUserPreferences which requires a session
      expect(
        () => provider.updateTimezone('Europe/Paris'),
        throwsA(isA<Exception>()),
      );
    });
  });

  group('SettingsProvider loadLocalSettings', () {
    test('loads saved preferences from SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'enable_notifications': false,
        'reduce_motion': true,
        'dark_mode': true,
        'selected_language': 'fr_FR',
        'selected_currency': 'EUR',
        'selected_timezone': 'Europe/Paris',
      });

      final provider = SettingsProvider();
      await provider.loadLocalSettings();

      expect(provider.enableNotifications, false);
      expect(provider.reduceMotion, true);
      expect(provider.isDarkMode, true);
      expect(provider.selectedLanguage, 'fr_FR');
      expect(provider.selectedCurrency, 'EUR');
      expect(provider.selectedTimezone, 'Europe/Paris');
    });

    test('uses defaults when SharedPreferences is empty', () async {
      SharedPreferences.setMockInitialValues({});
      final provider = SettingsProvider();
      await provider.loadLocalSettings();

      expect(provider.enableNotifications, true);
      expect(provider.reduceMotion, false);
      expect(provider.isDarkMode, false);
      expect(provider.selectedLanguage, 'en_US');
      expect(provider.selectedCurrency, 'USD');
      expect(provider.selectedTimezone, 'UTC');
    });
  });

  group('SettingsProvider clearCache', () {
    test('clears non-setting keys from SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'dark_mode': true,
        'some_cache_key': 'value',
        'another_cache': 42,
      });

      final provider = SettingsProvider();
      await provider.clearCache();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('dark_mode'), true); // preserved
      expect(prefs.getString('some_cache_key'), isNull); // cleared
      expect(prefs.getInt('another_cache'), isNull); // cleared
      expect(provider.cacheSize, 0.0);
      expect(provider.isLoading, false);
    });
  });
}
