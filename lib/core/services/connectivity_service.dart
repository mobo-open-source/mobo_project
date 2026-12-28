import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Centralized connectivity service to check device network status and real internet access.
class ConnectivityService {
  ConnectivityService._();
  /// The shared singleton instance.
  static final ConnectivityService instance = ConnectivityService._();

  /// Test hook: when true, [ensureInternetOrThrow] and [ensureServerReachable]
  /// pass without probing, so a sign-in can run against a fake server.
  @visibleForTesting
  static bool assumeReachableForTesting = false;

  final Connectivity _connectivity = Connectivity();
  final StreamController<bool> _internetController = StreamController<bool>.broadcast();
  final StreamController<bool> _serverController = StreamController<bool>.broadcast();
  bool _lastInternetReachable = false;
  bool _lastServerReachable = true; // default optimistic until checked
  String? _currentServerUrl;

  /// Listen to real internet reachability changes (not just network type)
  Stream<bool> get onInternetChanged => _internetController.stream;

  /// Listen to current server reachability changes. Emits true when reachable, false otherwise.
  Stream<bool> get onServerChanged => _serverController.stream;

  /// Start monitoring connectivity.
  ///
  /// Probes internet and server reachability immediately and again whenever the
  /// device's network type changes, publishing changes on [onInternetChanged] and
  /// [onServerChanged]. Call it once at start-up: it does not guard against being
  /// called twice, and each call registers another listener.
  void startMonitoring() {
    // Initial probe
    _probeInternet();
    _probeServer();
    _connectivity.onConnectivityChanged.listen((List<ConnectivityResult> results) async {
      await _probeInternet();
      await _probeServer();
    });
  }

  Future<void> _probeInternet() async {
    final reachable = await hasInternetAccess();
    if (reachable != _lastInternetReachable) {
      _lastInternetReachable = reachable;
      _internetController.add(reachable);
    }
  }

  Future<void> _probeServer() async {
    final url = _currentServerUrl;
    if (url == null) return;
    // Only meaningful to probe server if we have internet
    if (!_lastInternetReachable) {
      // When internet is down, we implicitly consider server unreachable, but we don't spam stream unless state changes
      if (_lastServerReachable != false) {
        _lastServerReachable = false;
        _serverController.add(false);
      }
      return;
    }
    try {
      await ensureServerReachable(url);
      if (_lastServerReachable != true) {
        _lastServerReachable = true;
        _serverController.add(true);
      }
    } catch (_) {
      if (_lastServerReachable != false) {
        _lastServerReachable = false;
        _serverController.add(false);
      }
    }
  }

  /// Returns true if device has any network (wifi/mobile/ethernet)
  Future<bool> isNetworkAvailable() async {
    final List<ConnectivityResult> results = await _connectivity.checkConnectivity();
    return results.any((r) => r != ConnectivityResult.none);
  }

  /// DNS probe to confirm real internet access. Optionally specify host for enterprise networks.
  ///
  /// Resolves [host] with a 3 second timeout; returns `false` on lookup failure
  /// or timeout.
  Future<bool> hasInternetAccess({String host = 'example.com'}) async {
    try {
      final result = await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  /// Ensures internet is reachable, else throws [NoInternetException].
  Future<void> ensureInternetOrThrow() async {
    if (assumeReachableForTesting) return;
    final net = await isNetworkAvailable();
    if (!net) {
      throw NoInternetException('No network connection. Please check Wi‑Fi or mobile data.');
    }
    final online = await hasInternetAccess();
    if (!online) {
      throw NoInternetException('Connected to a network but no internet access.');
    }
  }

  /// Ensures the specified server host is reachable via DNS.
  ///
  /// Throws [ServerUnreachableException] if the host of [serverUrl] cannot be
  /// resolved within 3 seconds.
  Future<void> ensureServerReachable(String serverUrl) async {
    if (assumeReachableForTesting) return;
    try {
      final uri = Uri.parse(serverUrl);
      final host = uri.host.isNotEmpty ? uri.host : serverUrl;
      final res = await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
      if (res.isEmpty) {
        throw ServerUnreachableException('Unable to reach server host: $host');
      }
    } on Exception {
      throw ServerUnreachableException('Unable to reach server. Please verify the URL and network.');
    }
  }

  /// Set current server URL to be monitored for reachability. Pass null to clear.
  void setCurrentServerUrl(String? serverUrl) {
    _currentServerUrl = serverUrl;
    // Re-probe when server changes
    _probeServer();
  }

  /// Returns last known server reachability state. If no server set, returns true.
  bool get lastKnownServerReachable => _currentServerUrl == null ? true : _lastServerReachable;
}

/// Thrown when the device has no network connection, or has one without
/// internet access.
class NoInternetException implements Exception {
  final String message;
  NoInternetException(this.message);
  @override
  String toString() => 'NoInternetException: $message';
}

/// Thrown when the configured Odoo server host cannot be resolved or reached.
class ServerUnreachableException implements Exception {
  final String message;
  ServerUnreachableException(this.message);
  @override
  String toString() => 'ServerUnreachableException: $message';
}
