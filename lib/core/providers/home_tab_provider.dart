import 'package:flutter/material.dart';

/// Holds the selected home tab index. Not currently registered or used in the app;
/// `MainNavigationProvider` drives the bottom navigation.
class HomeTabProvider extends ChangeNotifier {
  int _currentIndex = 0;

  /// Index of the selected tab.
  int get currentIndex => _currentIndex;

  /// Selects tab [index], notifying listeners only if it changed.
  void setTab(int index) {
    if (_currentIndex != index) {
      _currentIndex = index;
      notifyListeners();
    }
  }

  /// Returns to the first tab.
  void reset() {
    if (_currentIndex != 0) {
      _currentIndex = 0;
      notifyListeners();
    }
  }
}
