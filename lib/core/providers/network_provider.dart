import 'dart:async';
import 'package:flutter/foundation.dart';
import '../services/connectivity_service.dart';

/// Central network state provider. Wraps ConnectivityService streams so any
/// widget or provider in the tree can watch online / server-reachable state
/// via Provider instead of managing raw stream subscriptions.
class NetworkProvider with ChangeNotifier {
  bool _isOnline = true;
  bool _isServerReachable = true;

  StreamSubscription<bool>? _internetSub;
  StreamSubscription<bool>? _serverSub;

  /// Whether the device has internet access.
  bool get isOnline => _isOnline;
  /// Whether the Odoo server could be reached on the last check.
  bool get isServerReachable => _isServerReachable;
  /// True when both [isOnline] and [isServerReachable] are true.
  bool get isFullyConnected => _isOnline && _isServerReachable;

  NetworkProvider() {
    // Seed synchronously from last-known state, then refine async.
    _isServerReachable = ConnectivityService.instance.lastKnownServerReachable;
    ConnectivityService.instance.hasInternetAccess().then((v) {
      if (_isOnline != v) {
        _isOnline = v;
        notifyListeners();
      }
    });

    _internetSub = ConnectivityService.instance.onInternetChanged.listen((online) {
      if (_isOnline != online) {
        _isOnline = online;
        notifyListeners();
      }
    });

    _serverSub = ConnectivityService.instance.onServerChanged.listen((reachable) {
      if (_isServerReachable != reachable) {
        _isServerReachable = reachable;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _internetSub?.cancel();
    _serverSub?.cancel();
    super.dispose();
  }
}
