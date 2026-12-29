import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/appsession.dart';
import 'odoo_session_manager.dart';
import '../utils/odoo_binary_util.dart';
import 'secure_storage_service.dart';

/// Service that manages the application session state, account storage, and authentication lifecycle.
///
/// This service acts as a central hub for session management, coordinating between
/// [OdooSessionManager] for backend interaction and local storage for account persistence.
class SessionService extends ChangeNotifier {
  /// The shared singleton instance (also returned by the factory constructor).
  static final SessionService instance = SessionService._internal();
  factory SessionService() => instance;
  SessionService._internal();

  AppSessionData? _currentSession;
  bool _isInitialized = false;
  List<Map<String, dynamic>> _storedAccounts = [];

  /// The active session, or `null` when nobody is logged in.
  AppSessionData? get currentSession => _currentSession;

  /// Whether [initialize] has completed.
  bool get isInitialized => _isInitialized;

  /// Whether a session is currently loaded. This does not check expiry.
  bool get hasValidSession => _currentSession != null;

  /// Metadata of the accounts saved on this device (name, URL, database, avatar,
  /// `isCurrent`). Passwords are never included; they live in [SecureStorageService].
  List<Map<String, dynamic>> get storedAccounts => _storedAccounts;

  /// Initializes the [SessionService].
  ///
  /// This sets up global session callbacks, loads the current session from persistent storage,
  /// retrieves the list of stored accounts, performing necessary password migrations,
  /// and ensures the current session is registered in the account list.
  Future<void> initialize() async {
    if (_isInitialized) {
      return;
    }

    // Set up session callbacks
    OdooSessionManager.setSessionCallbacks(
      onSessionUpdated: (sessionModel) {
        updateSession(sessionModel);

        // Automatically ensure this account is stored persistently
        // Use a slight delay to ensure the session is fully established if needed,
        // though calling it immediately is usually fine as storeAccount
        // will fetch additional user info if possible.
        // A failure here flags the account as needing re-authentication.
        storeAccount(sessionModel, sessionModel.password).catchError((_) {});
      },
      onSessionCleared: () {
        clearSession();
      },
      onSessionIdRotated: _adoptRotatedSessionId,
    );

    // Load current session
    _currentSession = await OdooSessionManager.getCurrentSession();

    // Load stored accounts
    await _loadStoredAccounts();

    // Ensure the current active session is recorded in the stored accounts list
    await _autoStoreCurrentSession();

    // Migrate passwords from SharedPreferences to secure storage
    await _migratePasswordsToSecureStorage();

    _isInitialized = true;

    notifyListeners();
  }

  /// Updates the current session state and notifies listeners.
  void updateSession(AppSessionData newSession) {
    _currentSession = newSession;
    notifyListeners();
  }

  /// Clears the current session from memory and notifies listeners.
  void clearSession() {
    _currentSession = null;
    notifyListeners();
  }

  /// Follows a session id Odoo rotated, without notifying listeners: the
  /// account is the same, so nothing on screen has to reload.
  Future<void> _adoptRotatedSessionId(String previousId, String newId) async {
    final current = _currentSession;
    if (current != null && current.sessionId == previousId) {
      _currentSession = current.copyWith(
        odooSession: current.odooSession.updateSessionId(newId),
      );
    }
  }

  /// Performs a full logout.
  ///
  /// This ends the session on the Odoo server, wipes stored account metadata,
  /// removes all cached passwords, and resets the local service state.
  ///
  /// The server session is ended with the id it accepts now (Odoo rotates it),
  /// in the background, so a slow or unreachable server never holds up the
  /// logout. The saved accounts carry no session of their own, so there is
  /// nothing else to end. Also wipes the whole secure storage (including the
  /// stored session id). Errors are swallowed, so a failure part-way leaves
  /// the remaining steps undone.
  Future<void> logout() async {
    try {
      final session = await OdooSessionManager.getCurrentSession();
      final sessionId = await OdooSessionManager.liveSessionId();

      // Clear the session locally
      await OdooSessionManager.logout();

      if (session != null) {
        unawaited(
          OdooSessionManager.endServerSession(
            url: session.serverUrl,
            database: session.database,
            sessionId: sessionId,
          ),
        );
      }

      // Clear stored accounts for privacy
      await _clearStoredAccountsData();

      // Clear password caches
      await _clearPasswordCaches();

      // Clear session service state
      clearSession();
    } catch (_) {}
  }

  // Account management methods

  /// Loads the list of accounts previously saved to [SharedPreferences].
  Future<void> _loadStoredAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      List<String> storedAccountsJson =
          prefs.getStringList('stored_accounts') ?? [];

      _storedAccounts = storedAccountsJson
          .map((json) {
            try {
              final decoded = Map<String, dynamic>.from(jsonDecode(json));

              return decoded;
            } catch (e) {
              return null;
            }
          })
          .where((account) => account != null)
          .cast<Map<String, dynamic>>()
          .toList();

      // Clean up any duplicate accounts
      await _cleanupDuplicateAccounts();

      notifyListeners();
    } catch (e) {
      _storedAccounts = [];
    }
  }

  /// Ensures the active session is present in the persistent account list.
  Future<void> _autoStoreCurrentSession() async {
    if (_currentSession == null) return;

    final currentUrlNormalized = _normalizeUrl(_currentSession!.serverUrl);

    // Check if current session is already stored
    final currentExists = _storedAccounts.any((account) {
      final accountUrl = _normalizeUrl(
        account['serverUrl']?.toString() ?? account['url']?.toString() ?? '',
      );
      final accountUserId = (account['userId'] ?? account['id'])?.toString();
      return accountUserId == _currentSession!.userId.toString() &&
          accountUrl == currentUrlNormalized &&
          account['database'] == _currentSession!.database;
    });

    if (!currentExists) {
      // A server that never answers must not hold up the start of the app. The
      // account is still stored if the answer comes later.
      await storeAccount(
        _currentSession!,
        '',
      ).timeout(const Duration(seconds: 15), onTimeout: () {});
    }
  }

  /// Removes duplicate account entries from the local storage list.
  Future<void> _cleanupDuplicateAccounts() async {
    final uniqueAccounts = <String, Map<String, dynamic>>{};

    // Scrub credentials that older versions may have left in the account list.
    bool scrubbed = false;
    for (final account in _storedAccounts) {
      if (account.remove('sessionId') != null) scrubbed = true;
      if (account.containsKey('password')) scrubbed = true;
      final legacyPassword = account.remove('password')?.toString() ?? '';
      if (legacyPassword.isNotEmpty) {
        // Keep the user signed in: move it to secure storage first.
        final id = account['userId'] ?? account['id'];
        final login = account['username'] ?? account['email'];
        final db = account['database'];
        final secure = SecureStorageService.instance;
        await secure.storePassword('password_${id}_$db', legacyPassword);
        await secure.storePassword('password_${login}_$db', legacyPassword);
      }
    }

    for (final account in _storedAccounts) {
      final userId = (account['userId'] ?? account['id'])?.toString() ?? '';
      final serverUrl = _normalizeUrl(
        account['serverUrl']?.toString() ?? account['url']?.toString() ?? '',
      );
      final database = account['database']?.toString() ?? '';

      if (userId.isEmpty || serverUrl.isEmpty || database.isEmpty) {
        continue;
      }

      final key = '${userId}_${serverUrl}_$database';

      if (!uniqueAccounts.containsKey(key)) {
        uniqueAccounts[key] = account;
      }
    }

    final originalCount = _storedAccounts.length;
    _storedAccounts = uniqueAccounts.values.toList();

    if (scrubbed || _storedAccounts.length != originalCount) {
      await _saveStoredAccountsWithRetry();
    }
  }

  /// Saves an account's metadata and password for future sessions.
  ///
  /// Metadata such as user name and server URL are stored in [SharedPreferences],
  /// while the [password] is stored using [SecureStorageService].
  ///
  /// The user's display name and avatar are fetched from the server on a
  /// best-effort basis. When [markAsCurrent] is true the account becomes the
  /// current one. If saving the password fails, the account is flagged
  /// `needsReauth` and the error is rethrown. An empty [password] leaves any
  /// stored password untouched.
  Future<void> storeAccount(
    AppSessionData session,
    String password, {
    bool markAsCurrent = true,
  }) async {
    try {
      String? imageBase64;
      String userDisplayName = session.userLogin;

      // Try to fetch user details including image
      try {
        final client = await OdooSessionManager.getClient();

        if (client != null && session.userId != null) {
          final userDetails = await client.callKw({
            'model': 'res.users',
            'method': 'read',
            'args': [
              [session.userId],
              ['name', 'image_1920'],
            ],
            'kwargs': {}, // Add missing 'kwargs': {} here
          });

          if (userDetails is List && userDetails.isNotEmpty) {
            final user = userDetails.first as Map;
            final n = user['name'];
            if (n != null && n != false) {
              userDisplayName = n.toString();
            }
            final img = OdooBinaryUtil.toBase64(user['image_1920']);
            if (img != null) {
              // Skip SVG images — Image.memory cannot render them and
              // switch_account_widget would crash on decode.
              try {
                final raw = Base64Decoder().convert(img);
                final preview = String.fromCharCodes(
                  raw.take(200).toList(),
                  0,
                  raw.length.clamp(0, 200),
                );
                if (!preview.toLowerCase().contains('<svg')) {
                  imageBase64 = img;
                }
              } catch (_) {
                // If we can't decode/inspect, skip the image to be safe.
              }
            }
          }
        }
      } catch (e) {}

      // Create account data (WITHOUT password - stored securely)
      final accountData = {
        'id': session.userId.toString(),
        'userId': session.userId.toString(),
        'name': userDisplayName,
        'userName': userDisplayName,
        'email': session.userLogin,
        'username': session.userLogin,
        'url': _normalizeUrl(session.serverUrl),
        'serverUrl': _normalizeUrl(session.serverUrl),
        'database': session.database,
        'isCurrent': markAsCurrent,
        'lastLogin': DateTime.now().toIso8601String(),
        'imageBase64': imageBase64?.isNotEmpty == true ? imageBase64 : null,
      };

      // Mark all other accounts as not current only if this account is being marked as current
      if (markAsCurrent) {
        for (var account in _storedAccounts) {
          account['isCurrent'] = false;
        }
      }

      // Check if account already exists
      final normalizedUrl = _normalizeUrl(session.serverUrl);
      final existingIndex = _storedAccounts.indexWhere((account) {
        final accountUrl = _normalizeUrl(
          account['serverUrl']?.toString() ?? account['url']?.toString() ?? '',
        );
        final accountUserId = (account['userId'] ?? account['id'])?.toString();
        return accountUserId == session.userId.toString() &&
            accountUrl == normalizedUrl &&
            account['database'] == session.database;
      });

      if (existingIndex != -1) {
        _storedAccounts[existingIndex] = accountData;
      } else {
        _storedAccounts.insert(0, accountData);
      }

      await _saveStoredAccountsWithRetry();

      // Store password with multiple patterns
      if (password.isNotEmpty) {
        try {
          await _storePasswordWithMultiplePatterns(session, password);
        } catch (_) {
          // The account is saved but its password is not. Flag it so the
          // account switcher asks the user to sign in again instead of
          // failing later with a vague "password missing" error.
          accountData['needsReauth'] = 'true';
          await _saveStoredAccountsWithRetry();
          notifyListeners();
          rethrow;
        }
      }

      notifyListeners();
    } catch (e) {
      rethrow;
    }
  }

  /// Securely stores the [password] using multiple key patterns for robustness.
  Future<void> _storePasswordWithMultiplePatterns(
    AppSessionData session,
    String password,
  ) async {
    if (password.isEmpty) return;

    // Errors propagate to the caller: a password that was not saved must not
    // look like it was.
    final secureStorage = SecureStorageService.instance;

    // Store password with multiple patterns for reliable retrieval
    await secureStorage.storePassword(
      'password_${session.userId}_${session.database}',
      password,
    );
    await secureStorage.storePassword(
      'password_${session.userLogin}_${session.database}',
      password,
    );
  }

  /// Attempts to retrieve a password from secure storage using various key patterns.
  ///
  /// Looks up the keys `password_<userId>_<database>` and
  /// `password_<username>_<database>` for [accountData]; returns `null` if none
  /// is found.
  Future<String?> retrievePasswordWithMultiplePatterns(
    Map<String, dynamic> accountData,
  ) async {
    try {
      final secureStorage = SecureStorageService.instance;
      final userId = accountData['id'] ?? accountData['userId'];
      final username = accountData['username'] ?? accountData['email'];
      final database = accountData['database'];

      // Try multiple password patterns in secure storage
      List<String> passwordKeys = [
        'password_${userId}_$database',
        'password_${username}_$database',
      ];

      // Try each password key pattern
      for (String key in passwordKeys) {
        final password = await secureStorage.getPassword(key);
        if (password != null && password.isNotEmpty) {
          return password;
        }
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  /// Persists the [_storedAccounts] list to local storage with exponential backoff retry.
  Future<void> _saveStoredAccountsWithRetry() async {
    int maxRetries = 3;
    for (int attempt = 1; attempt <= maxRetries; attempt++) {
      try {
        final prefs = await SharedPreferences.getInstance();

        // JSON encode accounts
        final updatedAccountsJson = _storedAccounts
            .map((account) => jsonEncode(account))
            .toList();

        await prefs.setStringList('stored_accounts', updatedAccountsJson);

        return; // Success
      } catch (e) {
        if (attempt == maxRetries) {
        } else {
          await Future.delayed(Duration(milliseconds: 100 * attempt));
        }
      }
    }
  }

  /// Removes an account and its metadata from the stored account list.
  ///
  /// Does nothing for an out-of-range [accountIndex]. Passwords in secure storage
  /// are not removed.
  Future<void> removeStoredAccount(int accountIndex) async {
    if (accountIndex < 0 || accountIndex >= _storedAccounts.length) {
      return;
    }

    _storedAccounts.removeAt(accountIndex);
    await _saveStoredAccountsWithRetry();
    notifyListeners();
  }

  /// Direct update of both memory state and global Odoo session manager.
  ///
  /// Returns `true` on success and `false` if the update failed.
  Future<bool> updateSessionDirectly(AppSessionData newSession) async {
    try {
      // Update the current session
      _currentSession = newSession;

      // Update OdooSessionManager
      await OdooSessionManager.updateSession(newSession);

      // Notify listeners
      notifyListeners();

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Convenience method to switch the active session to a different account.
  Future<bool> switchToAccount(AppSessionData newSession) async {
    return await updateSessionDirectly(newSession);
  }

  // Legacy method for compatibility with login provider
  /// Compatibility method for updating credentials of the current active session.
  ///
  /// Stores [password] for the current session (the [username] argument is
  /// ignored). Does nothing when there is no session.
  Future<void> updateAccountCredentials(
    String username,
    String password,
  ) async {
    if (_currentSession != null) {
      await _storePasswordWithMultiplePatterns(_currentSession!, password);
    }
  }

  /// Permanently removes account list metadata from storage.
  Future<void> _clearStoredAccountsData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('stored_accounts');
      _storedAccounts = [];
    } catch (e) {}
  }

  /// Wipes all stored passwords from the device's secure storage.
  Future<void> _clearPasswordCaches() async {
    try {
      // Clear all passwords from secure storage
      await SecureStorageService.instance.clearAll();
    } catch (e) {}
  }

  /// Migrate passwords from SharedPreferences to secure storage
  Future<void> _migratePasswordsToSecureStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Check if migration already done
      if (prefs.getBool('passwords_migrated') == true) {
        return;
      }

      final secureStorage = SecureStorageService.instance;

      // Migrate all password keys from SharedPreferences
      final allKeys = prefs.getKeys();
      for (final key in allKeys) {
        if (key.startsWith('password_')) {
          final password = prefs.getString(key);
          if (password != null && password.isNotEmpty) {
            await secureStorage.storePassword(key, password);
            await prefs.remove(key);
          }
        }
      }

      // Mark migration as complete
      await prefs.setBool('passwords_migrated', true);
    } catch (e) {}
  }

  /// Normalizes a URL by trimming, lowercasing, and removing trailing slashes.
  String _normalizeUrl(String url) {
    String normalized = url.trim().toLowerCase();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }
}
