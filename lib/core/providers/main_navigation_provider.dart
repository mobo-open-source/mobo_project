import 'package:flutter/material.dart';

class MainNavigationProvider with ChangeNotifier {
  int _selectedIndex = 0;

  int get selectedIndex => _selectedIndex;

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

  void reset() {
    _selectedIndex = 0;
    _timerFocusPending = false;
    notifyListeners();
  }
}
