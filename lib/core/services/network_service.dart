import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'device_user_agent.dart';

/// Network service providing custom HTTP clients with configurable SSL bypass
/// for connecting to Odoo servers with self-signed certificates
class NetworkService {
  /// Get a custom HTTP client with optional SSL certificate bypass
  /// 
  /// This is useful for connecting to Odoo servers with self-signed certificates
  /// or internal environments where certificate validation may fail.
  /// 
  /// The bypass is opt-in: it is controlled by the `ssl_bypass_enabled` flag in
  /// [SharedPreferences] (default off) and there is no UI switch for it yet.
  /// [DatabaseService] and the 2FA WebView honour the same flag.
  /// 
  /// WARNING: SSL bypass reduces security by accepting all certificates.
  /// Use with caution and only enable when necessary.
  ///
  /// Returns a new client on every call; the caller is responsible for closing it.
  static Future<http.BaseClient> getClient() async {
    final prefs = await SharedPreferences.getInstance();
    final sslBypassEnabled = prefs.getBool('ssl_bypass_enabled') ?? false;

    if (sslBypassEnabled) {
      final httpClient = HttpClient()
        ..badCertificateCallback =
            (X509Certificate cert, String host, int port) => true;
      return DeviceUserAgentClient(IOClient(httpClient));
    } else {
      // Use default HTTP client but ensure it's a BaseClient
      return DeviceUserAgentClient(IOClient(HttpClient()));
    }
  }

  /// Enable or disable SSL bypass.
  ///
  /// Persists the `ssl_bypass_enabled` flag in [SharedPreferences]; it applies to
  /// clients created after the change.
  static Future<void> setSslBypassEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('ssl_bypass_enabled', enabled);
  }

  /// Check if SSL bypass is currently enabled.
  ///
  /// Reads the `ssl_bypass_enabled` flag from [SharedPreferences]; `false` if unset.
  static Future<bool> isSslBypassEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('ssl_bypass_enabled') ?? false;
  }
}
