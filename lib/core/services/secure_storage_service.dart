import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Service for securely storing sensitive data such as the Odoo session id and
/// account passwords.
///
/// Wraps `flutter_secure_storage` (encrypted shared preferences on Android,
/// Keychain on iOS). Access it through [instance].
class SecureStorageService {
  /// The shared singleton instance.
  static final SecureStorageService instance = SecureStorageService._internal();
  SecureStorageService._internal();

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static const _sessionIdKey = 'odoo_session_id';

  /// Store the Odoo session id (a bearer credential) securely.
  Future<void> writeSessionId(String sessionId) =>
      _storage.write(key: _sessionIdKey, value: sessionId);

  /// Read the stored Odoo session id, if any.
  Future<String?> readSessionId() => _storage.read(key: _sessionIdKey);

  /// Delete the stored Odoo session id.
  Future<void> deleteSessionId() => _storage.delete(key: _sessionIdKey);

  /// Store a password securely under [key].
  ///
  /// Does nothing when [password] is empty, so an existing value is never
  /// overwritten with a blank one.
  Future<void> storePassword(String key, String password) async {
    if (password.isEmpty) return;
    await _storage.write(key: key, value: password);
  }

  /// Retrieve the password stored under [key], or `null` if there is none.
  Future<String?> getPassword(String key) async {
    return await _storage.read(key: key);
  }

  /// Delete a specific password
  Future<void> deletePassword(String key) async {
    await _storage.delete(key: key);
  }

  /// Delete every stored entry whose key contains [pattern] as a substring.
  ///
  /// Reads all keys in secure storage, so this is not limited to password keys.
  Future<void> deletePasswordsByPattern(String pattern) async {
    final allKeys = await _storage.readAll();
    for (final key in allKeys.keys) {
      if (key.contains(pattern)) {
        await _storage.delete(key: key);
      }
    }
  }

  /// Delete everything held in secure storage, including passwords and the
  /// stored Odoo session id.
  Future<void> clearAll() async {
    await _storage.deleteAll();
  }

  /// Check if a password exists for a key
  Future<bool> hasPassword(String key) async {
    final value = await _storage.read(key: key);
    return value != null && value.isNotEmpty;
  }
}
