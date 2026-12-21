import 'package:flutter/material.dart';

/// Tracks which bottom-navigation tab is selected (0 Dashboard, 1 Projects,
/// 2 Tasks, 3 Timesheets) so any screen can switch tabs.
class MainNavigationProvider with ChangeNotifier {
  int _selectedIndex = 0;

  /// Index of the selected bottom-navigation tab.
  int get selectedIndex => _selectedIndex;

  /// Selects tab [index], notifying listeners only if it changed.
  void setIndex(int index) {
    if (_selectedIndex != index) {
      _selectedIndex = index;
      notifyListeners();
    }
  }

  bool _timerFocusPending = false;

  /// Opens the dashboard and asks it to scroll its running-timer card into
  /// view (tapping the floating timer chip). Notifies even when the dashboard
  /// is already selected, so an open dashboard can react too.
  void requestTimerFocus() {
    _selectedIndex = 0;
    _timerFocusPending = true;
    notifyListeners();
  }

  /// Whether a [requestTimerFocus] is waiting; clears it. The dashboard calls
  /// this when it is created or notified, so only one instance acts on it.
  bool consumeTimerFocus() {
    final pending = _timerFocusPending;
    _timerFocusPending = false;
    return pending;
  }

  /// Returns to the Dashboard tab and clears any pending timer focus request.
  void reset() {
    _selectedIndex = 0;
    _timerFocusPending = false;
    notifyListeners();
  }
}
