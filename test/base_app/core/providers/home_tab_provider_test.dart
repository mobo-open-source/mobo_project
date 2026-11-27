import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_project/base_app/core/providers/home_tab_provider.dart';

void main() {
  group('HomeTabProvider', () {
    late HomeTabProvider provider;

    setUp(() {
      provider = HomeTabProvider();
    });

    test('initial index is 0', () {
      expect(provider.currentIndex, 0);
    });

    test('setTab changes the current index', () {
      provider.setTab(2);
      expect(provider.currentIndex, 2);
    });

    test('setTab with same index is a no-op (no extra notification)', () {
      int notificationCount = 0;
      provider.addListener(() => notificationCount++);

      provider.setTab(1);
      expect(notificationCount, 1);

      // Setting same index again should not notify
      provider.setTab(1);
      expect(notificationCount, 1);
    });

    test('setTab with different index notifies listeners', () {
      int notificationCount = 0;
      provider.addListener(() => notificationCount++);

      provider.setTab(1);
      provider.setTab(3);
      expect(notificationCount, 2);
    });

    test('reset returns to index 0', () {
      provider.setTab(3);
      expect(provider.currentIndex, 3);

      provider.reset();
      expect(provider.currentIndex, 0);
    });

    test('reset when already at 0 is a no-op', () {
      int notificationCount = 0;
      provider.addListener(() => notificationCount++);

      // Already at 0, reset should not notify
      provider.reset();
      expect(notificationCount, 0);
    });
  });
}
