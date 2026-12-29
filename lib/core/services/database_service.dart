import 'dart:convert';
import 'dart:io';

import 'device_user_agent.dart';
import 'network_service.dart';

/// Thrown when the server refuses to list its databases (`list_db = False`).
class DatabaseListAccessDenied implements Exception {
  const DatabaseListAccessDenied();

  @override
  String toString() => 'DatabaseListAccessDenied';
}

/// Service for fetching database lists directly from Odoo servers via RPC.
class DatabaseService {
  /// Fetches the list of available databases for a given [url].
  ///
  /// Normalises [url] (adds `https://` when no scheme is given, strips a trailing
  /// slash) and POSTs a JSON-RPC call to `/web/database/list`. Returns an empty
  /// list when the server answers without a database list, and throws
  /// [DatabaseListAccessDenied] when it refuses to list them. Self-signed
  /// certificates are accepted only if the opt-in SSL bypass flag is on (see
  /// [NetworkService]).
  ///
  /// Throws an [Exception] wrapping any network, timeout or parsing failure.
  Future<List<String>> fetchDatabaseList(String url) async {
    try {
      String normalizedUrl = url.trim();
      if (!normalizedUrl.startsWith('http://') &&
          !normalizedUrl.startsWith('https://')) {
        normalizedUrl = 'https://$normalizedUrl';
      }
      if (normalizedUrl.endsWith('/')) {
        normalizedUrl = normalizedUrl.substring(0, normalizedUrl.length - 1);
      }

      // Certificates are validated unless the user has explicitly opted in to
      // trusting self-signed certificates (see NetworkService).
      final bool allowBadCerts = await NetworkService.isSslBypassEnabled();
      final HttpClient httpClient = HttpClient()
        ..connectionTimeout = const Duration(seconds: 12)
        ..idleTimeout = const Duration(seconds: 10)
        ..maxConnectionsPerHost = 5
        ..userAgent = DeviceUserAgent.value;
      if (allowBadCerts) {
        httpClient.badCertificateCallback =
            (X509Certificate cert, String host, int port) => true;
      }

      final request = await httpClient.postUrl(
        Uri.parse('$normalizedUrl/web/database/list'),
      );

      request.headers.set('Content-Type', 'application/json');
      request.write(
        jsonEncode({'jsonrpc': '2.0', 'method': 'call', 'params': {}, 'id': 1}),
      );

      final response = await request.close();
      final responseBody = await response.transform(utf8.decoder).join();
      httpClient.close();

      final jsonResponse = jsonDecode(responseBody);
      if (jsonResponse['result'] is List) {
        return (jsonResponse['result'] as List)
            .map((db) => db.toString())
            .toList();
      }
      if (jsonResponse is Map && _isAccessDenied(jsonResponse['error'])) {
        throw const DatabaseListAccessDenied();
      }
      return [];
    } on DatabaseListAccessDenied {
      rethrow;
    } catch (e) {
      throw Exception('Error fetching database list: $e');
    }
  }

  /// Whether a JSON-RPC [error] is Odoo's refusal to list its databases.
  static bool _isAccessDenied(Object? error) {
    final data = error is Map ? error['data'] : null;
    if (data is! Map) return false;
    final message = '${data['message']}'.toLowerCase();
    return '${data['name']}'.contains('AccessDenied') ||
        message.contains('access denied') ||
        message.contains('database management functions blocked');
  }
}