import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_project/features/settings/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('SettingsProvider.clearCache', () {
    test(
      'keeps the "get started seen" flag so the intro is not replayed',
      () async {
        SharedPreferences.setMockInitialValues({
          'hasSeenGetStarted': true,
          'some_cache_key': 'value',
        });

        await SettingsProvider().clearCache();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('hasSeenGetStarted'), isTrue);
        expect(prefs.getString('some_cache_key'), isNull);
      },
    );
  });
}
