import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_project/core/providers/main_navigation_provider.dart';

void main() {
  group('MainNavigationProvider', () {
    late MainNavigationProvider provider;

    setUp(() {
      provider = MainNavigationProvider();
    });

    test('initial selectedIndex is 0', () {
      expect(provider.selectedIndex, 0);
    });

    test('setIndex changes the selected index', () {
      provider.setIndex(2);
      expect(provider.selectedIndex, 2);
    });

    test('setIndex with same value is a no-op', () {
      int notificationCount = 0;
      provider.addListener(() => notificationCount++);

      provider.setIndex(1);
      expect(notificationCount, 1);

      // Same index — should not notify again
      provider.setIndex(1);
      expect(notificationCount, 1);
    });

    test('setIndex with different values notifies each time', () {
      int notificationCount = 0;
      provider.addListener(() => notificationCount++);

      provider.setIndex(1);
      provider.setIndex(2);
      provider.setIndex(3);
      expect(notificationCount, 3);
    });

    test('reset always resets to 0 and notifies', () {
      provider.setIndex(4);
      expect(provider.selectedIndex, 4);

      int notificationCount = 0;
      provider.addListener(() => notificationCount++);

      provider.reset();
      expect(provider.selectedIndex, 0);
      expect(notificationCount, 1);
    });

    test('reset when already at 0 still notifies', () {
      // MainNavigationProvider.reset() always calls notifyListeners()
      int notificationCount = 0;
      provider.addListener(() => notificationCount++);

      provider.reset();
      expect(provider.selectedIndex, 0);
      expect(notificationCount, 1);
    });
  });
}
