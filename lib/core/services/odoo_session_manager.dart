import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../models/appsession.dart';
import '../../features/login/services/odoo_server_database.dart';
import 'secure_storage_service.dart';
import 'connectivity_service.dart';
import 'device_user_agent.dart';

/// Thrown when the server has ended the active session (an Odoo "Log out" of
/// the device, or a `db_name` change). The user is signed out; the stored
/// password is never used to sign in again.
class SessionEndedException extends OdooSessionExpiredException {
  SessionEndedException() : super(userMessage);

  /// What the user is told.
  static const String userMessage =
      'Your session has expired. Please sign in again.';

  @override
  String toString() => userMessage;
}

/// Static manager class for handling raw Odoo sessions and RPC clients.
///
/// Keeps the active [AppSessionData] and a shared [OdooClient] in memory and
/// persists the session through [AppSessionData.saveToPrefs] (the session id and
/// password go to [SecureStorageService], the rest to [SharedPreferences]).
/// When the server rejects the session, it asks the server whether the session
/// still exists: if it does the call is retried once, if not the user is
/// signed out (see [callWithSession]). It also provides RPC wrappers that add
/// Odoo's multi-company context.
class OdooSessionManager {
  /// Every [OdooClient] the manager builds: its requests carry
  /// [DeviceUserAgent.value], so Odoo's Devices list names this phone.
  static OdooClient _newClient(String serverUrl, {OdooSession? sessionId}) {
    final client = OdooClient(
      serverUrl,
      sessionId: sessionId,
      httpClient: DeviceUserAgentClient(JsonCookiesClient()),
    );
    // One without a user is only being adopted or ended (see [_bareSession]).
    if (sessionId != null && sessionId.userId > 0) {
      _followRotation(client, sessionId.id);
    }
    return client;
  }

  /// Add to every request that sends a session cookie outside the RPC client
  /// (images, raw HTTP). Those responses are never read for a rotated cookie,
  /// so they must not be the request that triggers Odoo 19's periodic
  /// rotation: the new id would be lost, and the old one dies two minutes
  /// later.
  static const Map<String, String> skipSessionRotationHeader = {
    'X-Odoo-Skip-Session-Rotation-Interval': '1',
  };

  static OdooClient? _client;
  static AppSessionData? _cachedSession;
  static DateTime? _lastAuthTime;

  static const int _maxRetries = 3;
  static const Duration _baseDelay = Duration(milliseconds: 500);
  static const Duration _sessionCacheValidDuration = Duration(minutes: 5);

  static Function(AppSessionData)? _onSessionUpdated;
  static Function()? _onSessionCleared;
  static Future<void> Function(String previousId, String newId)?
  _onSessionIdRotated;
  // Signs the user out once the server has ended the session. Concurrent
  // failures share one call through [_ending].
  static Future<void> Function()? _onSessionExpired;

  /// Test hook: installs [client] as the shared client and marks it freshly authenticated.
  @visibleForTesting
  static void setClientForTesting(OdooClient? client) {
    _client = client;
    _lastAuthTime = DateTime.now();
  }

  /// Test hook: installs [session] as the cached session.
  @visibleForTesting
  static void setSessionForTesting(AppSessionData? session) {
    _cachedSession = session;
    _lastAuthTime = DateTime.now();
  }

  /// Test hook: clears all in-memory state, callbacks and mocks.
  @visibleForTesting
  static void resetForTesting() {
    _client = null;
    _cachedSession = null;
    _lastAuthTime = null;
    _onSessionUpdated = null;
    _onSessionCleared = null;
    _onSessionIdRotated = null;
    _onSessionExpired = null;
    _quietDepth = 0;
    _check = null;
    _ending = null;
    _authenticateMock = null;
  }

  static Future<AppSessionData?> Function({
    required String serverUrl,
    required String database,
    required String username,
    required String password,
  })?
  _authenticateMock;

  /// Test hook: replaces the server authentication in [loginAndSaveSession] with
  /// [mock]; pass `null` to restore the real behaviour.
  @visibleForTesting
  static void setAuthenticateForTesting(
    Future<AppSessionData?> Function({
      required String serverUrl,
      required String database,
      required String username,
      required String password,
    })?
    mock,
  ) {
    _authenticateMock = mock;
  }

  /// Sets global callbacks for session lifecycle events.
  ///
  /// [onSessionUpdated] runs whenever the session changes (login, company
  /// switch); [onSessionCleared] runs after [logout]; [onSessionIdRotated]
  /// runs when Odoo has rotated the active session's id. Replaces any
  /// previously set callbacks.
  static void setSessionCallbacks({
    Function(AppSessionData)? onSessionUpdated,
    Function()? onSessionCleared,
    Future<void> Function(String previousId, String newId)? onSessionIdRotated,
  }) {
    _onSessionUpdated = onSessionUpdated;
    _onSessionCleared = onSessionCleared;
    _onSessionIdRotated = onSessionIdRotated;
  }

  /// Sets the callback that signs the user out once the server has ended the
  /// active session (see [callWithSession]). Kept as a separate setter so it
  /// doesn't disturb the existing single call site of [setSessionCallbacks].
  static void setSessionExpiredCallback(Future<void> Function() callback) {
    _onSessionExpired = callback;
  }

  /// Determines if an error is network-related or temporary.
  static bool _isRetryableError(Object e) {
    if (e is SocketException) return true;
    if (e is TimeoutException) return true;
    if (e is http.ClientException) return true;

    final errorStr = e.toString().toLowerCase();
    return errorStr.contains('connection reset') ||
        errorStr.contains('timed out') ||
        errorStr.contains('connection refused');
  }

  /// Restores a previously saved session and forces a specific company context.
  ///
  /// Reuses the saved session id (no password login), makes [companyId] the
  /// selected company, extends the expiry by 24 hours, persists the result and
  /// fires the session-updated callback. Returns `false` if [companyId] is not
  /// positive, there is no saved session, or the device or server is
  /// unreachable.
  static Future<bool> restoreSession({required int companyId}) async {
    if (companyId <= 0) return false;

    final saved = await getCurrentSession();
    if (saved == null) return false;

    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(saved.serverUrl);

      final OdooClient client = _newClient(
        saved.serverUrl,
        sessionId: saved.odooSession,
      );

      List<int> allowed = [...saved.allowedCompanyIds];

      if (allowed.isEmpty && saved.userId != 0) {
        try {
          final userCompanies = await _fetchUserCompanies(client, saved.userId);
          final loadedAllowed =
              (userCompanies['company_ids'] as List<int>? ?? []);
          if (loadedAllowed.isNotEmpty) allowed = loadedAllowed;
        } catch (e) {}
      }

      if (!allowed.contains(companyId)) {
        allowed.add(companyId);
      }

      final refreshed = saved.copyWith(
        expiresAt: DateTime.now().add(const Duration(hours: 24)),
        selectedCompanyId: companyId,
        allowedCompanyIds: <int>{...allowed}.toList(),
      );

      _client = client;
      _cachedSession = refreshed;
      _lastAuthTime = DateTime.now();
      await refreshed.saveToPrefs();
      ConnectivityService.instance.setCurrentServerUrl(refreshed.serverUrl);
      _onSessionUpdated?.call(refreshed);
      return true;
    } on NoInternetException catch (_) {
      return false;
    } on ServerUnreachableException catch (_) {
      return false;
    } catch (e) {
      return false;
    }
  }

  /// Detects authentication-related errors in Odoo responses.
  static bool _isAuthError(Object e) {
    final errorStr = e.toString().toLowerCase();
    return errorStr.contains('401') ||
        errorStr.contains('unauthorized') ||
        errorStr.contains('access denied') ||
        errorStr.contains('invalid session') ||
        errorStr.contains('session expired') ||
        errorStr.contains('authentication') ||
        errorStr.contains('forbidden') ||
        errorStr.contains('403') ||
        // Odoo redirects an expired session to its HTML login page instead
        // of returning a JSON-RPC error — the client's JSON decoder then
        // throws a FormatException whose message embeds that HTML, e.g.
        // "FormatException: Unexpected character (at character 1)\n<!DOCTYPE html>".
        // Without this, that failure mode never gets classified as an auth
        // error, so the session is never checked.
        errorStr.contains('<!doctype html') ||
        errorStr.contains('<html');
  }

  /// Retrieves the current session data from cache or preferences.
  ///
  /// On first call it rebuilds the session and the [OdooClient] from storage,
  /// extends a non-expired session by 24 hours and points
  /// [ConnectivityService] at its server. Returns `null` if nothing is stored or
  /// reading it fails.
  static Future<AppSessionData?> getCurrentSession() async {
    if (_cachedSession != null) return _cachedSession;

    try {
      var saved = await AppSessionData.fromPrefs();
      if (saved == null) return null;

      if (!saved.isExpired) {
        final extendedExpiry = DateTime.now().add(const Duration(hours: 24));
        saved = saved.copyWith(expiresAt: extendedExpiry);
        await saved.saveToPrefs();
      }

      _client = _newClient(saved.serverUrl, sessionId: saved.odooSession);
      _cachedSession = saved;
      _lastAuthTime = DateTime.now();
      ConnectivityService.instance.setCurrentServerUrl(saved.serverUrl);

      // Sessions saved before the version was persisted come back without
      // one; look it up in the background instead of assuming Odoo 16.
      if (saved.odooSession.serverVersion.isEmpty) {
        unawaited(_refreshServerVersion(saved));
      }

      return saved;
    } catch (e) {
      return null;
    }
  }

  /// Fetches the server's major version (public endpoint, no auth needed) and
  /// stores it on the cached/saved session. Best-effort: failures are ignored
  /// and retried the next time the session is restored.
  static Future<void> _refreshServerVersion(AppSessionData session) async {
    try {
      final response = await http
          .post(
            Uri.parse('${session.serverUrl}/web/webclient/version_info'),
            headers: {
              'Content-Type': 'application/json',
              'User-Agent': DeviceUserAgent.value,
            },
            body: jsonEncode({
              'jsonrpc': '2.0',
              'method': 'call',
              'params': {},
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return;
      final result = (jsonDecode(response.body) as Map)['result'];
      final info = result is Map ? result['server_version_info'] : null;
      if (info is! List || info.isEmpty) return;
      final version = info.first.toString();
      if (int.tryParse(version) == null) return;

      final current = _cachedSession;
      // Session may have been replaced (logout / account switch) meanwhile.
      if (current == null || current.odooSession.id != session.odooSession.id) {
        return;
      }
      final o = current.odooSession;
      final updated = current.copyWith(
        odooSession: OdooSession(
          id: o.id,
          userId: o.userId,
          partnerId: o.partnerId,
          companyId: o.companyId,
          allowedCompanies: o.allowedCompanies,
          userLogin: o.userLogin,
          userName: o.userName,
          userLang: o.userLang,
          userTz: o.userTz,
          isSystem: o.isSystem,
          dbName: o.dbName,
          serverVersion: version,
        ),
      );
      _cachedSession = updated;
      await updated.saveToPrefs();
    } catch (_) {
      // Intentionally ignored.
    }
  }

  /// Returns the in-memory session without touching storage; `null` if none is loaded yet.
  static AppSessionData? getCachedSessionSync() {
    return _cachedSession;
  }

  /// Returns the persisted `isLoggedIn` flag. This does not check expiry or
  /// contact the server.
  static Future<bool> isSessionValid() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('isLoggedIn') ?? false;
  }

  /// Performs login against the Odoo server and saves the resulting session.
  ///
  /// If [sessionId] is given (for example from the 2FA flow) it is verified via
  /// `/web/session/get_session_info` instead of logging in with [password].
  /// [serverVersion] seeds the stored server version, and [autoLoadCompanies]
  /// controls whether the user's allowed companies are fetched. On success the
  /// session and the last server URL and database are persisted and the
  /// session-updated callback fires. Transient network errors are retried up to
  /// three times.
  ///
  /// Returns `false` when the credentials or session id are rejected. Throws an
  /// [Exception] for empty parameters or an HTML (non-Odoo) response, and
  /// rethrows two-factor/TOTP errors, [NoInternetException] and
  /// [ServerUnreachableException].
  static Future<bool> loginAndSaveSession({
    required String serverUrl,
    required String database,
    required String userLogin,
    required String password,
    String? sessionId,
    String? serverVersion,
    bool autoLoadCompanies = true,
  }) async {
    // Validate inputs
    if (serverUrl.isEmpty || database.isEmpty || userLogin.isEmpty) {
      throw Exception('Invalid login parameters');
    }

    if (_authenticateMock != null) {
      final session = await _authenticateMock!(
        serverUrl: serverUrl,
        database: database,
        username: userLogin,
        password: password,
      );
      if (session != null) {
        _cachedSession = session;
        _lastAuthTime = DateTime.now();
        await session.saveToPrefs();
        ConnectivityService.instance.setCurrentServerUrl(session.serverUrl);
        _onSessionUpdated?.call(session);
        return true;
      }
      return false;
    }

    // Normalize server URL: remove trailing slashes and normalize format
    String normalizedUrl = serverUrl.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = 'https://$normalizedUrl';
    }
    // Remove trailing slashes
    while (normalizedUrl.endsWith('/')) {
      normalizedUrl = normalizedUrl.substring(0, normalizedUrl.length - 1);
    }

    // Connectivity checks
    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(normalizedUrl);
    } catch (e) {
      rethrow;
    }

    OdooClient client = _newClient(normalizedUrl);

    // Retry authentication on transient failures
    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        OdooSession odooSession;
        if (sessionId != null && sessionId.isNotEmpty) {
          final adopted = await _sessionFromId(
            normalizedUrl,
            sessionId,
            database: database,
            userLogin: userLogin,
            serverVersion: serverVersion,
          );
          if (adopted == null) return false;
          odooSession = adopted;
          client = _newClient(normalizedUrl, sessionId: odooSession);
        } else {
          odooSession = await client.authenticate(
            database,
            userLogin,
            password,
          );
        }

        List<int> allowedCompanyIds = [];
        int? selectedCompanyId;

        if (autoLoadCompanies) {
          try {
            final userInfo = await _fetchUserCompanies(
              client,
              odooSession.userId,
            );

            // Only override if company 1 is actually allowed, otherwise keep 1 as default.
            final fetchedAllowed =
                (userInfo['company_ids'] as List?)?.cast<int>() ?? [];

            if (fetchedAllowed.isNotEmpty) {
              selectedCompanyId =
                  userInfo['company_id'] ?? fetchedAllowed.first;
              allowedCompanyIds = fetchedAllowed.isNotEmpty
                  ? fetchedAllowed
                  : [1];
            }
          } catch (e) {
            // Fallback: keep company 1
            selectedCompanyId = 3;
            allowedCompanyIds = [1];
          }
        }

        final sessionData = AppSessionData(
          odooSession: odooSession,
          password: password,
          serverUrl: normalizedUrl,
          database: database,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
          selectedCompanyId: selectedCompanyId,
          allowedCompanyIds: allowedCompanyIds,
        );

        await sessionData.saveToPrefs();

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('lastServerUrl', normalizedUrl);
        await prefs.setString('lastDatabase', database);

        _client = client;
        _cachedSession = sessionData;
        _lastAuthTime = DateTime.now();

        ConnectivityService.instance.setCurrentServerUrl(normalizedUrl);
        _onSessionUpdated?.call(sessionData);
        await OdooServerDatabase.rememberDatabase(normalizedUrl, database);

        return true;
      } catch (e) {
        // Handle HTML response error
        if (e is FormatException && e.toString().contains('<html>')) {
          throw Exception(
            'Server returned HTML instead of JSON. Please check server URL and ensure Odoo is running.',
          );
        }

        final errorStr = e.toString().toLowerCase();

        // Handle 2FA/TOTP errors - these must be rethrown so LoginProvider can handle them
        if (errorStr.contains('two factor') ||
            errorStr.contains('2fa') ||
            errorStr.contains('totp')) {
          rethrow;
        }

        // Special case for the "Null" cast error which often means authentication failed via oooo_rpc
        if (errorStr.contains('null') && errorStr.contains('subtype')) {
          rethrow;
        }

        // Don't retry credential errors
        if (errorStr.contains('access denied') ||
            errorStr.contains('wrong login/password') ||
            errorStr.contains('invalid database')) {
          return false;
        }

        // Retry on connection errors
        if (attempt < _maxRetries && _isRetryableError(e)) {
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        // Non-retryable error or exhausted retries
        if (e is NoInternetException || e is ServerUnreachableException) {
          rethrow;
        }
        return false;
      }
    }

    return false;
  }

  /// The signed-in session [sessionId] on [serverUrl], described by Odoo's
  /// `/web/session/get_session_info`, or null when it has no signed-in user.
  static Future<OdooSession?> _sessionFromId(
    String serverUrl,
    String sessionId, {
    required String database,
    required String userLogin,
    String? serverVersion,
  }) async {
    final client = _newClient(
      serverUrl,
      sessionId: OdooSession(
        id: sessionId,
        dbName: database,
        userId: 0,
        partnerId: 0,
        companyId: 1,
        allowedCompanies: [],
        userLogin: userLogin,
        userName: '',
        userLang: 'en_US',
        userTz: 'UTC',
        isSystem: false,
        serverVersion: serverVersion ?? '',
      ),
    );
    final sessionInfo = await client.callRPC(
      '/web/session/get_session_info',
      'call',
      {},
    );

    if (sessionInfo == null ||
        sessionInfo['uid'] == null ||
        sessionInfo['uid'] == false) {
      return null;
    }

    return OdooSession(
      id: sessionId,
      dbName: database,
      userId: sessionInfo['uid'] as int,
      partnerId: sessionInfo['partner_id'] is int
          ? sessionInfo['partner_id']
          : 0,
      userLogin: sessionInfo['username']?.toString() ?? userLogin,
      userName: sessionInfo['name']?.toString() ?? '',
      userLang: sessionInfo['user_context']?['lang']?.toString() ?? 'en_US',
      userTz: sessionInfo['user_context']?['tz']?.toString() ?? 'UTC',
      isSystem: sessionInfo['is_system'] == true,
      serverVersion: sessionInfo['server_version']?.toString() ?? '',
      companyId: sessionInfo['company_id'] is int
          ? sessionInfo['company_id']
          : 1,
      allowedCompanies: [],
    );
  }

  static Future<Map<String, dynamic>> _fetchUserCompanies(
    OdooClient client,
    int userId,
  ) async {
    try {
      final result = await client.callKw({
        'model': 'res.users',
        'method': 'read',
        'args': [
          [userId],
          ['company_id', 'company_ids'],
        ],
        'kwargs': {},
      });

      if (result is List && result.isNotEmpty) {
        final userData = result[0];

        int? companyId;
        if (userData['company_id'] is int) {
          companyId = userData['company_id'];
        } else if (userData['company_id'] is List &&
            userData['company_id'].isNotEmpty) {
          companyId = userData['company_id'][0];
        }

        List<int> companyIds = [];
        if (userData['company_ids'] is List) {
          companyIds = (userData['company_ids'] as List)
              .map((e) => e is int ? e : null)
              .whereType<int>()
              .toList();
        }

        return {'company_id': companyId, 'company_ids': companyIds};
      }

      return {};
    } catch (e) {
      return {};
    }
  }

  /// Performs raw Odoo authentication RPC.
  ///
  /// Unlike [loginAndSaveSession] this does not persist the session or fire the
  /// callbacks: it only caches the session and client in memory and records the
  /// last server URL and database. Returns the new session. Throws if the
  /// parameters or [password] are empty, the device is offline, or authentication
  /// fails (transient errors are retried up to three times).
  ///
  /// If [sessionId] is given (a session already signed in through Odoo's login
  /// form) it is adopted as the sign-in: its user is read with
  /// `/web/session/get_session_info` instead of signing in with [password]
  /// again, and null is returned when it has none.
  static Future<AppSessionData?> authenticate({
    required String serverUrl,
    required String database,
    required String username,
    required String password,
    String? sessionId,
  }) async {
    if (serverUrl.isEmpty || database.isEmpty || username.isEmpty) {
      throw Exception('Invalid authentication parameters');
    }

    if (password.isEmpty) {
      throw Exception('Empty password - account needs re-authentication');
    }

    String normalizedUrl = serverUrl.trim();
    if (!normalizedUrl.startsWith('http://') &&
        !normalizedUrl.startsWith('https://')) {
      normalizedUrl = 'https://$normalizedUrl';
    }
    while (normalizedUrl.endsWith('/')) {
      normalizedUrl = normalizedUrl.substring(0, normalizedUrl.length - 1);
    }

    await ConnectivityService.instance.ensureInternetOrThrow();
    await ConnectivityService.instance.ensureServerReachable(normalizedUrl);

    var client = _newClient(normalizedUrl);

    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        final OdooSession odooSession;
        if (sessionId != null && sessionId.isNotEmpty) {
          final adopted = await _sessionFromId(
            normalizedUrl,
            sessionId,
            database: database,
            userLogin: username,
          );
          if (adopted == null) return null;
          odooSession = adopted;
          client = _newClient(normalizedUrl, sessionId: odooSession);
        } else {
          odooSession = await client.authenticate(database, username, password);
        }

        final sessionData = AppSessionData(
          odooSession: odooSession,
          password: password,
          serverUrl: normalizedUrl,
          database: database,
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
        );

        _cachedSession = sessionData;
        // Commit the new client immediately so mid-transition API calls hit the right server.
        _client = client;
        _lastAuthTime = DateTime.now();
        ConnectivityService.instance.setCurrentServerUrl(normalizedUrl);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('lastServerUrl', normalizedUrl);
        await prefs.setString('lastDatabase', database);
        await OdooServerDatabase.rememberDatabase(normalizedUrl, database);

        return sessionData;
      } catch (e) {
        if (e is FormatException && e.toString().contains('<html>')) {
          throw Exception(
            'Server returned HTML instead of JSON. Please check server URL.',
          );
        }

        if (e.toString().toLowerCase().contains('access denied') ||
            e.toString().toLowerCase().contains('wrong login/password')) {
          throw e;
        }

        if (attempt < _maxRetries && _isRetryableError(e)) {
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        throw e;
      }
    }

    throw Exception('Authentication failed after $_maxRetries attempts');
  }

  /// Persists [newSession] metadata to local storage and updates current state.
  ///
  /// Drops the shared client so the next call rebuilds it from the new session,
  /// then fires the session-updated callback.
  static Future<void> updateSession(AppSessionData newSession) async {
    _cachedSession = newSession;
    await newSession.saveToPrefs();

    // Clear client to force re-authentication
    _client = null;
    _lastAuthTime = null;

    ConnectivityService.instance.setCurrentServerUrl(newSession.serverUrl);
    _onSessionUpdated?.call(newSession);
  }

  /// Maps a login or authentication [error] to a user-friendly message.
  ///
  /// Returns an empty string for two-factor/TOTP indicators, which the login flow
  /// handles by redirecting to the 2FA screen.
  static String formatError(dynamic error) {
    if (error == null) return 'Authentication failed.';

    final errorStr = error.toString().toLowerCase();

    if (errorStr.contains('accessdenied') ||
        errorStr.contains('access denied') ||
        errorStr.contains('wrong login/password') ||
        errorStr.contains('invalid login') ||
        (errorStr.contains('{code: 200') &&
            errorStr.contains('accessdenied'))) {
      return 'Incorrect username or password. Please check your login credentials.';
    } else if (errorStr.contains('html instead of json') ||
        errorStr.contains('formatexception') ||
        errorStr.contains('<html>')) {
      return 'Server configuration issue. This may not be an Odoo server or the URL is incorrect.';
    } else if (errorStr.contains('user not found') ||
        errorStr.contains('no such user')) {
      return 'User account not found. Please check your email address or contact your administrator.';
    } else if (errorStr.contains('database') &&
        (errorStr.contains('not found') ||
            errorStr.contains('does not exist'))) {
      return 'Selected database is not available. Please choose a different database.';
    } else if (errorStr.contains('network') ||
        errorStr.contains('socket') ||
        errorStr.contains('unreachable')) {
      return 'Network connection failed. Please check your internet connection.';
    } else if (errorStr.contains('timeout')) {
      return 'Connection timed out. The server may be slow or unreachable.';
    } else if (errorStr.contains('unauthorized') || errorStr.contains('403')) {
      return 'Access denied. Your account may not have permission to access this database.';
    } else if (errorStr.contains('server') || errorStr.contains('500')) {
      return 'Server error occurred. Please try again later or contact your administrator.';
    } else if (errorStr.contains('ssl') || errorStr.contains('certificate')) {
      return 'SSL connection failed. Try using HTTP instead of HTTPS.';
    } else if (errorStr.contains('connection refused')) {
      return 'Server is not responding. Please verify the server URL and try again.';
    } else if (errorStr.contains('null') && errorStr.contains('subtype')) {
      // 2FA redirection indicator
      return '';
    } else if (errorStr.contains('two factor') ||
        errorStr.contains('2fa') ||
        errorStr.contains('totp')) {
      return ''; // Handled by redirection
    } else {
      return 'Login failed. Please check your credentials and server settings.';
    }
  }

  /// Provides access to the shared [OdooClient] instance.
  ///
  /// Returns `null` instead of throwing when there is no session; see
  /// [getClientEnsured].
  static Future<OdooClient?> getClient() async {
    try {
      return await getClientEnsured();
    } catch (e) {
      return null;
    }
  }

  /// Returns the shared [OdooClient].
  ///
  /// The client is reused for 5 minutes, then rebuilt from the stored session id
  /// (never a password login, which would also break 2FA). When there is no
  /// internet it returns a client that is not kept, still with the session: an
  /// on-premise server can be reachable without it. Throws [StateError] if
  /// there is no session.
  static Future<OdooClient> getClientEnsured() async {
    final session = await getCurrentSession();
    if (session == null) {
      throw StateError('No Odoo session available. Please login.');
    }

    // Past the app-side expiry the client is rebuilt from the stored session
    // cookie below, which the server honours for as long as the session
    // lives. It is not renewed with the password: a session the server ended
    // has to stay ended (see [callWithSession]).

    // Don't reuse a client whose session is no longer the active account's:
    // `odoo_rpc` empties its id when Odoo answers that the session expired,
    // even for a call made straight through it.
    final live = _client?.sessionId;
    final stale =
        live != null && (live.id.isEmpty || live.userId != session.userId);
    if (_client != null &&
        !stale &&
        _lastAuthTime != null &&
        DateTime.now().difference(_lastAuthTime!) <
            _sessionCacheValidDuration) {
      return _client!;
    }

    // Create new client using existing session
    try {
      await ConnectivityService.instance.ensureInternetOrThrow();
      await ConnectivityService.instance.ensureServerReachable(
        session.serverUrl,
      );

      // The client being replaced may have followed a rotation on a call made
      // straight through it; that id is the one the server still knows.
      final previous = _client;
      if (previous != null) await _persistRotatedSessionId(previous);
      // The user may have been signed out while the server was looked up; the
      // old session must not be saved again.
      final current = await getCurrentSession();
      if (current == null) {
        throw StateError('No Odoo session available. Please login.');
      }

      final client = _newClient(
        current.serverUrl,
        sessionId: current.odooSession,
      );

      _client = client;
      _lastAuthTime = DateTime.now();

      // Update session expiry locally
      final updatedSession = current.copyWith(
        expiresAt: DateTime.now().add(const Duration(hours: 24)),
      );
      _cachedSession = updatedSession;
      await updatedSession.saveToPrefs();

      return client;
    } on NoInternetException catch (_) {
      final current = _cachedSession ?? session;
      return _newClient(current.serverUrl, sessionId: current.odooSession);
    }
  }

  /// Runs [action] with the shared client.
  ///
  /// When it fails the way a dead session does (Odoo's session-expired fault,
  /// an HTML page where JSON was due, or an auth error), the server is asked
  /// whether the session still exists. If it does, [action] is retried once.
  /// If it does not, the user is signed out and [SessionEndedException] is
  /// thrown; the stored password is never used to sign in again. Connectivity
  /// errors, and a check that can't tell (see [sessionInfoOf]), are rethrown.
  static Future<T> callWithSession<T>(
    Future<T> Function(OdooClient client) action,
  ) async {
    final client = await getClientEnsured();
    final account = await getCurrentSession();
    // Read before the call: `odoo_rpc` clears the client's id itself when
    // Odoo answers that the session expired.
    final sessionId = client.sessionId?.id ?? '';

    try {
      final result = await action(client);
      await _persistRotatedSessionId(client);
      return result;
    } catch (e) {
      // Don't retry on connectivity issues
      if (e is NoInternetException || e is ServerUnreachableException) {
        rethrow;
      }

      if (!_mayBeEndedSession(e)) {
        // The response that failed may still have carried the rotated cookie.
        // Not so for a dead session: its cookie is a new, anonymous one.
        await _persistRotatedSessionId(client);
        rethrow;
      }

      // A client built without a session says nothing about the user's.
      if (sessionId.isEmpty) rethrow;

      // Nor does the session of an account the user has switched away from
      // while the call ran, and the call is not one to repeat on the new one.
      if (await _switchedSince(account)) rethrow;

      if ((client.sessionId?.id ?? '').isEmpty && identical(client, _client)) {
        // The client dropped its id. Whatever the check below finds, even
        // nothing, the next call needs one built from the stored id.
        _client = null;
        _lastAuthTime = null;
      }

      // About the id in use now: Odoo may have replaced the one this call
      // started with, or the user has signed in again since.
      if (!await _checkSessionOnce(await liveSessionId())) {
        await _endSession();
        throw SessionEndedException();
      }
      final retry = await getClientEnsured();
      final result = await action(retry);
      await _persistRotatedSessionId(retry);
      return result;
    }
  }

  /// Set while [withoutEndingSession] runs.
  static int _quietDepth = 0;

  /// Shared in-flight check, so concurrent failures ask the server once.
  static Future<bool>? _check;

  /// Shared in-flight sign-out, so concurrent failures sign out once.
  static Future<void>? _ending;

  /// Runs [body] without signing out when a session turns out to be ended:
  /// the call still throws [SessionEndedException], and [body] decides.
  static Future<T> withoutEndingSession<T>(Future<T> Function() body) async {
    _quietDepth++;
    try {
      return await body();
    } finally {
      _quietDepth--;
    }
  }

  /// Asks the server whether the active session still holds, and signs out
  /// if it does not.
  ///
  /// For moments with no call to fail, such as the app coming back to the
  /// foreground after the user logged the device out in Odoo. An unreachable
  /// server, or no one signed in, changes nothing.
  static Future<void> verifySession() async {
    try {
      if (await getCurrentSession() == null) return;
      final sessionId = await liveSessionId();
      if (sessionId.isEmpty) return;
      if (!await _checkSessionOnce(sessionId)) await _endSession();
    } catch (_) {
      // Unreachable is not ended; the next call will tell.
    }
  }

  /// Whether [e] is what Odoo answers a session it no longer has: its
  /// session-expired fault, or an HTML page where JSON was due (its login
  /// page, or a 404 once `db_name` has moved the server to another database).
  static bool _mayBeEndedSession(Object e) =>
      e is OdooSessionExpiredException ||
      e is FormatException ||
      _isAuthError(e);

  static Future<bool> _checkSessionOnce(String sessionId) => _check ??=
      _sessionStillValid(sessionId).whenComplete(() => _check = null);

  /// Whether [sessionId] is still the signed-in user's session. Throws when
  /// that can't be told (see [sessionInfoOf]).
  static Future<bool> _sessionStillValid(String sessionId) async {
    final session = await getCurrentSession();
    if (session == null) return false;
    final info = await sessionInfoOf(
      serverUrl: session.serverUrl,
      sessionId: sessionId,
    );
    // The answer is about the account that was in use when it was asked for.
    if (await _switchedSince(session)) throw _serverFailed();
    final uid = info?['uid'];
    if (uid is int && uid > 0 && uid == session.userId) return true;
    // Nor does it say anything about an id that has replaced this one since.
    if (await liveSessionId() != sessionId) throw _serverFailed();
    return false;
  }

  /// Whether the user has switched accounts since [before] was the one in use.
  static Future<bool> _switchedSince(AppSessionData? before) async {
    final now = await getCurrentSession();
    return before != null &&
        now != null &&
        (now.userId != before.userId ||
            now.database != before.database ||
            now.serverUrl != before.serverUrl);
  }

  /// What Odoo at [serverUrl] says of [sessionId], or null once it no longer
  /// has that session: its session-expired fault, or a 404 for a database it
  /// no longer serves.
  ///
  /// Throws when that can't be told: the server cannot be reached, a proxy or
  /// Wi-Fi login page answers in its place, or Odoo reports a fault of its
  /// own. None of those ends a session.
  static Future<Map<String, dynamic>?> sessionInfoOf({
    required String serverUrl,
    required String sessionId,
  }) async {
    final server = Uri.parse(Uri.parse(serverUrl).origin);
    final client = DeviceUserAgentClient();
    try {
      var response = await _askForSession(client, server, sessionId);
      if (response.statusCode == 404) {
        // Odoo 16 and later also answer 404 while PostgreSQL is down. Asked
        // again after the health check, in case it came back in between.
        await _checkDatabaseServer(client, server);
        response = await _askForSession(client, server, sessionId);
        if (response.statusCode == 404) return null;
      }
      if (response.statusCode != 200) throw _serverFailed();

      dynamic answer;
      try {
        answer = jsonDecode(response.body);
      } on FormatException {
        throw _serverFailed();
      }
      final error = answer is Map ? answer['error'] : null;
      if (error is Map && (error['code'] == 100 || error['code'] == 404)) {
        return null;
      }
      final result = answer is Map ? answer['result'] : null;
      if (result is! Map) throw _serverFailed();
      return Map<String, dynamic>.from(result);
    } on http.ClientException {
      // Its text names this URL, which the error screens read as an expired
      // session.
      throw _serverFailed();
    } finally {
      client.close();
    }
  }

  static Future<http.Response> _askForSession(
    http.Client client,
    Uri server,
    String sessionId,
  ) => client
      .post(
        server.replace(path: '/web/session/get_session_info'),
        headers: {
          'Content-Type': 'application/json',
          'Cookie': 'session_id=$sessionId',
          'ngrok-skip-browser-warning': 'true',
          ...skipSessionRotationHeader,
        },
        body: jsonEncode({
          'jsonrpc': '2.0',
          'method': 'call',
          'params': const {},
        }),
      )
      .timeout(const Duration(seconds: 20));

  /// Throws while Odoo at [server] reports that it can't reach PostgreSQL, and
  /// while it is not Odoo that answers: a proxy or tunnel can give a 404 for
  /// every page as long as Odoo is stopped.
  ///
  /// Odoo 15 and older have no health page (404), but they end the session
  /// themselves when PostgreSQL is down.
  static Future<void> _checkDatabaseServer(
    http.Client client,
    Uri server,
  ) async {
    final health = await client
        .get(
          server.replace(
            path: '/web/health',
            queryParameters: const {'db_server_status': '1'},
          ),
        )
        .timeout(const Duration(seconds: 20));
    if (health.statusCode == 200 && _isHealthAnswer(health.body)) return;
    if (health.statusCode == 404 && await _odooAnswers(client, server)) return;
    throw _serverFailed();
  }

  /// Whether [body] is Odoo's health answer. A website that answers in Odoo's
  /// place can give a 200 for every address.
  static bool _isHealthAnswer(String body) {
    try {
      final answer = jsonDecode(body);
      return answer is Map && answer['status'] != null;
    } on FormatException {
      return false;
    }
  }

  /// Whether Odoo itself answers at [server]: every version older than the
  /// health page has this one, with or without a database.
  static Future<bool> _odooAnswers(http.Client client, Uri server) async {
    final response = await client
        .post(
          server.replace(path: '/web/webclient/version_info'),
          headers: {
            'Content-Type': 'application/json',
            'ngrok-skip-browser-warning': 'true',
          },
          body: jsonEncode({
            'jsonrpc': '2.0',
            'method': 'call',
            'params': const {},
          }),
        )
        .timeout(const Duration(seconds: 20));
    try {
      final answer = jsonDecode(response.body);
      final result = answer is Map ? answer['result'] : null;
      return result is Map && result['server_version'] != null;
    } on FormatException {
      return false;
    }
  }

  static ServerUnreachableException _serverFailed() =>
      ServerUnreachableException(
        'Unable to connect to the server. It may be offline or restarting.',
      );

  /// An [OdooSession] carrying only what a request needs: its id.
  static OdooSession _bareSession(String sessionId, String database) =>
      OdooSession(
        id: sessionId,
        userId: 0,
        partnerId: 0,
        userLogin: '',
        userName: '',
        userLang: '',
        userTz: '',
        isSystem: false,
        dbName: database,
        serverVersion: '',
        companyId: 0,
        allowedCompanies: const [],
      );

  static Future<void> _endSession() {
    if (_quietDepth > 0) return Future.value();
    return _ending ??= Future(() async {
      if (await getCurrentSession() == null) return;
      await _onSessionExpired?.call();
    }).whenComplete(() => _ending = null);
  }

  /// Ends [sessionId] on the server at [url]. Best effort: the local sign-out
  /// is what signs the user out, so this never throws.
  static Future<void> endServerSession({
    required String url,
    required String database,
    required String sessionId,
  }) async {
    if (url.isEmpty || sessionId.isEmpty) return;
    final client = _newClient(
      url,
      sessionId: _bareSession(sessionId, database),
    );
    try {
      await client.destroySession().timeout(const Duration(seconds: 10));
    } catch (_) {
    } finally {
      client.close();
    }
  }

  /// The id the server accepts for the active session now: the live client's
  /// when it belongs to the signed-in user, else the stored one.
  static Future<String> liveSessionId() async {
    final session = await getCurrentSession();
    if (session == null) return '';
    final live = _client?.sessionId;
    if (live != null && live.id.isNotEmpty && live.userId == session.userId) {
      return live.id;
    }
    return session.sessionId;
  }

  /// Stores the id Odoo rotated the session to, so the next client built, the
  /// next launch and the logout use an id the server still knows.
  ///
  /// Odoo 19 and 20 rotate it every three hours and delete the old one two
  /// minutes later. `odoo_rpc` follows the rotation in memory only.
  static Future<void> _persistRotatedSessionId(OdooClient client) async {
    final live = client.sessionId;
    final cached = _cachedSession;
    if (live == null || live.id.isEmpty || cached == null) return;
    // The account may have been switched while the request was in flight;
    // only the one this client was built for may have its id replaced.
    if (!identical(client, _client) || live.userId != cached.userId) return;
    await _replaceSessionId(cached.sessionId, live.id);
  }

  /// Stores the ids Odoo rotates [client]'s session to, starting from [id],
  /// as they arrive: also from calls made straight through the client, and
  /// from clients that are not kept ([getClientEnsured] without internet).
  static void _followRotation(OdooClient client, String id) {
    var stored = id;
    client.sessionStream.listen((_) {
      // Empty by now if that answer said the session expired: the cookie it
      // came with is a new, anonymous one.
      final live = client.sessionId?.id ?? '';
      if (live.isEmpty || live == stored) return;
      final previous = stored;
      stored = live;
      unawaited(_replaceSessionId(previous, live));
    });
  }

  /// Puts [id] wherever [previousId] is stored: the active session, the
  /// secure storage and [SessionService]'s copy.
  static Future<void> _replaceSessionId(String previousId, String id) async {
    if (previousId.isEmpty || id == previousId) return;
    try {
      final cached = _cachedSession;
      if (cached != null && cached.sessionId == previousId) {
        _cachedSession = cached.copyWith(
          odooSession: cached.odooSession.updateSessionId(id),
        );
      }
      if (_client?.sessionId?.id == previousId) {
        // Another client followed the rotation. The shared one must not put
        // the old id back ([_persistRotatedSessionId]).
        _client = null;
        _lastAuthTime = null;
      }
      final storage = SecureStorageService.instance;
      if (await storage.readSessionId() == previousId) {
        await storage.writeSessionId(id);
      }
      await _onSessionIdRotated?.call(previousId, id);
    } catch (_) {}
  }

  /// Safe wrapper for callKw with automatic company context injection
  /// This is the recommended method for all RPC calls to ensure proper multi-company support
  ///
  /// Equivalent to [callKwWithCompany].
  static Future<dynamic> safeCallKw(Map<String, dynamic> payload) {
    return callKwWithCompany(payload);
  }

  /// Safe wrapper for callKw WITHOUT company context injection
  /// Use this only for system-level calls that should not be company-filtered
  static Future<dynamic> safeCallKwWithoutCompany(
    Map<String, dynamic> payload,
  ) {
    return callWithSession((client) => client.callKw(payload));
  }

  /// Safe wrapper for callRPC
  /// Calls a raw JSON-RPC [path] with [method] and [args] through [callWithSession].
  static Future<dynamic> safeCallRPC(
    String path,
    String method,
    Map<String, dynamic> args,
  ) {
    return callWithSession((client) => client.callRPC(path, method, args));
  }

  /// Returns the companies (`id` and `name`, sorted by name) the current user may
  /// access, or an empty list on any failure.
  ///
  /// This performs:
  /// 1) Read user's company_ids
  /// 2) search_read on res.company for id, name
  static Future<List<Map<String, dynamic>>> getAllowedCompaniesList() async {
    try {
      final client = await getClientEnsured();
      final session = await getCurrentSession();
      if (session == null) return [];

      // 1) Get the allowed company IDs from the user record
      final info = await _fetchUserCompanies(client, session.userId);
      final ids = (info['company_ids'] as List?)?.cast<int>() ?? [];

      if (ids.isEmpty) {
        // Fallback to current company if allowed list is empty
        final currentId = info['company_id'] as int?;
        if (currentId != null) {
          ids.add(currentId);
        } else {
          return [];
        }
      }

      // 2) Fetch details for ONLY those specific IDs
      final companiesRes = await safeCallKwWithoutCompany({
        'model': 'res.company',
        'method': 'search_read',
        'args': [
          [
            ['id', 'in', ids],
          ],
        ],
        'kwargs': {
          'fields': ['id', 'name'],
          'order': 'name asc',
        },
      });

      if (companiesRes is List) {
        return companiesRes.cast<Map<String, dynamic>>();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Bundles the allowed companies and the currently selected company id for a
  /// company picker, as `{'companies': [...], 'selectedCompanyId': int?}`.
  static Future<Map<String, dynamic>> getCompaniesForDropdown() async {
    final companies = await getAllowedCompaniesList();
    final selectedId = await getSelectedCompanyId();
    return {'companies': companies, 'selectedCompanyId': selectedId};
  }

  /// Make authenticated HTTP request with retry logic
  ///
  /// Sends a GET (or a JSON POST when [body] is given) to [url] with the current
  /// session cookie and a 20 second timeout. An HTML response (expired session)
  /// makes it ask the server whether the session still exists: if not, the
  /// user is signed out and [SessionEndedException] is thrown, otherwise the
  /// request is retried. 502/503/504 responses and transient network errors
  /// are retried up to three times. Throws an [Exception] if there is no
  /// session or the request keeps failing.
  Future<http.Response> makeAuthenticatedRequest(
    String url, {
    Map<String, dynamic>? body,
  }) async {
    final session = await getCurrentSession();
    if (session == null) {
      throw Exception('No active Odoo session');
    }
    final sessionId = await liveSessionId();

    final headers = {
      'Cookie': 'session_id=$sessionId',
      ...skipSessionRotationHeader,
      'Content-Type': 'application/json',
      'Accept':
          'application/pdf,application/octet-stream,application/json;q=0.9,*/*;q=0.8',
      'X-Requested-With': 'XMLHttpRequest',
      'Referer': '${session.serverUrl}/web',
      'User-Agent': DeviceUserAgent.value,
    };

    http.Response? lastResponse;
    for (int attempt = 1; attempt <= _maxRetries; attempt++) {
      try {
        final uri = Uri.parse(url);
        final future = body != null
            ? http.post(uri, headers: headers, body: jsonEncode(body))
            : http.get(uri, headers: headers);
        final response = await future.timeout(const Duration(seconds: 20));

        // Check for HTML response (session expired)
        final contentType = response.headers['content-type'] ?? '';
        final isHtml =
            contentType.contains('text/html') ||
            (response.bodyBytes.isNotEmpty &&
                String.fromCharCodes(
                  response.bodyBytes.take(64),
                ).toLowerCase().contains('<!doctype html'));

        if (isHtml && attempt < _maxRetries) {
          if (!await _checkSessionOnce(sessionId)) {
            await _endSession();
            throw SessionEndedException();
          }
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        // Retry on server errors
        if ([502, 503, 504].contains(response.statusCode) &&
            attempt < _maxRetries) {
          lastResponse = response;
          final delay = _baseDelay * attempt;
          await Future.delayed(delay);
          continue;
        }

        return response;
      } catch (e) {
        if (attempt >= _maxRetries || !_isRetryableError(e)) rethrow;
        final delay = _baseDelay * attempt;
        await Future.delayed(delay);
      }
    }

    if (lastResponse != null) return lastResponse;
    throw Exception('Request to $url failed after $_maxRetries attempts');
  }

  /// The id of the company selected in the app, from the session or, failing
  /// that, from `selected_company_id` in [SharedPreferences]; `null` if unknown.
  static Future<int?> getSelectedCompanyId() async {
    // First check if we have it in the cached session
    final session = await getCurrentSession();
    if (session?.companyId != null) {
      return session!.companyId;
    }

    // Fallback to reading from preferences directly
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getInt('selected_company_id');
    } catch (_) {
      return null;
    }
  }

  /// The ids of the companies enabled for requests, from the session or, failing
  /// that, from `selected_allowed_company_ids` in [SharedPreferences]; empty if unknown.
  static Future<List<int>> getSelectedAllowedCompanyIds() async {
    // First check if we have it in the cached session
    final session = await getCurrentSession();
    if (session != null && session.allowedCompanyIds.isNotEmpty) {
      return session.allowedCompanyIds;
    }

    // Fallback to reading from preferences directly
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList('selected_allowed_company_ids') ?? [];
      return raw.map((e) => int.tryParse(e) ?? -1).where((e) => e > 0).toList();
    } catch (_) {
      return [];
    }
  }

  /// Makes [companyId] the selected company and stores [allowedCompanyIds] (with
  /// [companyId] added if missing) on the session.
  ///
  /// Persists the session and fires the session-updated callback. Does nothing
  /// when there is no session.
  static Future<void> updateCompanySelection({
    required int companyId,
    required List<int> allowedCompanyIds,
  }) async {
    final session = await getCurrentSession();
    if (session == null) {
      return;
    }

    // Ensure selected company is in allowed companies
    List<int> finalAllowedIds = [...allowedCompanyIds];
    if (!finalAllowedIds.contains(companyId)) {
      finalAllowedIds.add(companyId);
    }

    // Update session with new company info
    final updatedSession = session.copyWith(
      selectedCompanyId: companyId,
      allowedCompanyIds: finalAllowedIds,
    );

    _cachedSession = updatedSession;
    await updatedSession.saveToPrefs();

    _onSessionUpdated?.call(updatedSession);
  }

  /// Fetches fresh session info from Odoo (/web/session/get_session_info).
  /// Returns the raw response which includes user_companies, company_id, etc.
  /// This is the same data the Odoo web client uses for multi-company switching.
  ///
  /// Returns `null` on failure. An ended session goes through the same check
  /// and sign-out as other RPC calls.
  static Future<Map<String, dynamic>?> getSessionInfo() async {
    try {
      // Routed through callWithSession (not a raw client.callRPC call) so an
      // ended session hitting this endpoint signs the user out like every
      // other RPC call, instead of the failure being swallowed here.
      final result = await callWithSession(
        (client) => client.callRPC('/web/session/get_session_info', 'call', {}),
      );
      if (result is Map<String, dynamic>) return result;
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Lightweight session refresh: fetches `/web/session/get_session_info` and
  /// updates the local cached session with the latest company context from the
  /// server WITHOUT performing a full password re-authentication.
  ///
  /// Use this after a company switch, so a re-auth cannot overwrite the
  /// company context we just applied.
  static Future<bool> refreshSessionInfo() async {
    try {
      final info = await getSessionInfo();
      if (info == null) return false;

      final session = await getCurrentSession();
      if (session == null) return false;

      // Parse the current company from session_info
      int? companyId;
      if (info['company_id'] is int) {
        companyId = info['company_id'] as int;
      } else if (info['user_companies'] is Map) {
        // Odoo 15+ exposes it as user_companies.current_company (an id; a
        // [id, name] pair on 12–14).
        final current = (info['user_companies'] as Map)['current_company'];
        if (current is int) {
          companyId = current;
        } else if (current is List &&
            current.isNotEmpty &&
            current.first is int) {
          companyId = current.first as int;
        }
      }

      // Parse allowed companies from user_companies if present (Odoo 17/18 style)
      List<int> allowedIds = [];
      final userCompaniesRaw = info['user_companies'];
      if (userCompaniesRaw is Map) {
        try {
          final allowedRaw = userCompaniesRaw['allowed_companies'];
          if (allowedRaw is Map) {
            allowedIds = allowedRaw.keys
                .map((k) => int.tryParse(k.toString()) ?? -1)
                .where((id) => id > 0)
                .toList();
          }
        } catch (_) {
          // Fallback to existing if parsing fails
          allowedIds = session.allowedCompanyIds;
        }
      }

      if (allowedIds.isEmpty) {
        allowedIds = session.allowedCompanyIds;
      }

      // Ensure the active company is in the allowed list
      if (companyId != null && !allowedIds.contains(companyId)) {
        allowedIds.add(companyId);
      }

      final updatedSession = session.copyWith(
        selectedCompanyId: companyId ?? session.selectedCompanyId,
        allowedCompanyIds: allowedIds,
      );

      _cachedSession = updatedSession;
      await updatedSession.saveToPrefs();
      _onSessionUpdated?.call(updatedSession);

      return true;
    } catch (e) {
      return false;
    }
  }

  /// Clears the selected company and the allowed-company list on the session,
  /// persists it and fires the session-updated callback.
  static Future<void> clearCompanySelection() async {
    final session = await getCurrentSession();
    if (session == null) return;

    final updatedSession = session.copyWith(
      selectedCompanyId: null,
      allowedCompanyIds: [],
    );

    _cachedSession = updatedSession;
    await updatedSession.saveToPrefs();

    _onSessionUpdated?.call(updatedSession);
  }

  /// Call Odoo method with company context
  /// Automatically injects company_id and allowed_company_ids into the request context
  static Future<dynamic> callKwWithCompany(
    Map<String, dynamic> payload, {
    int? companyId,
    List<int>? allowedCompanyIds,
  }) async {
    final map = Map<String, dynamic>.from(payload);

    Map<String, dynamic> kwargs = {};
    final rawKwargs = map['kwargs'];
    if (rawKwargs is Map) {
      kwargs = rawKwargs.map((key, value) => MapEntry(key.toString(), value));
    }

    Map<String, dynamic> ctx = {};
    final rawCtx = kwargs['context'];
    if (rawCtx is Map) {
      ctx = rawCtx.map((key, value) => MapEntry(key.toString(), value));
    }

    int? selectedCompany = companyId;
    List<int>? allowed = allowedCompanyIds;

    if (selectedCompany == null || allowed == null) {
      final session = await getCurrentSession();
      selectedCompany ??= session?.companyId ?? await getSelectedCompanyId();
      allowed ??= session?.allowedCompanyIds.isNotEmpty == true
          ? session!.allowedCompanyIds
          : await getSelectedAllowedCompanyIds();
    }

    if (selectedCompany != null) {
      ctx['company_id'] = selectedCompany;

      // Ensure selected company is in allowed companies
      List<int> finalAllowed = [...(allowed)];
      if (!finalAllowed.contains(selectedCompany)) {
        finalAllowed.add(selectedCompany);
      }

      ctx['allowed_company_ids'] = <int>{...finalAllowed}.toList();
    }

    kwargs['context'] = ctx;
    map['kwargs'] = kwargs;

    return callWithSession((client) => client.callKw(map));
  }

  // Every company the user belongs to (not just the one selected in the app),
  // cached per session. Used by [callKwRecordScoped].
  static List<int>? _allUserCompanyIds;
  static String? _allUserCompanyIdsKey;

  static Future<List<int>> _getAllUserCompanyIds(
    AppSessionData? session,
  ) async {
    if (session == null) return const [];
    final key =
        '${session.serverUrl}|${session.database}|${session.odooSession.userId}';
    if (_allUserCompanyIds != null && _allUserCompanyIdsKey == key) {
      return _allUserCompanyIds!;
    }
    try {
      final client = await getClientEnsured();
      final info = await _fetchUserCompanies(
        client,
        session.odooSession.userId,
      );
      final ids = (info['company_ids'] as List?)?.cast<int>() ?? const <int>[];
      if (ids.isNotEmpty) {
        _allUserCompanyIds = ids;
        _allUserCompanyIdsKey = key;
        return ids;
      }
    } catch (_) {}
    return session.allowedCompanyIds;
  }

  /// RPC for an operation on ONE EXISTING record (write/unlink, its
  /// attachments, followers, chatter…).
  ///
  /// Odoo's multi-company record rule is `company_id in company_ids`, where
  /// `company_ids` comes from the `allowed_company_ids` context. The normal
  /// [callKwWithCompany] sends only the company selected in the app, so
  /// editing a task of another company the user belongs to failed with "This
  /// seems to be a multi-company issue…". Here every company of the user is
  /// allowed (like ticking all companies in the Odoo web client) and the
  /// record's own company ([recordCompanyId], when known) is the active one.
  /// Don't use this for creating records — those should belong to the
  /// company selected in the app.
  static Future<dynamic> callKwRecordScoped(
    Map<String, dynamic> payload, {
    int? recordCompanyId,
  }) async {
    final map = Map<String, dynamic>.from(payload);
    final kwargs = <String, dynamic>{};
    final rawKwargs = map['kwargs'];
    if (rawKwargs is Map) {
      rawKwargs.forEach((k, v) => kwargs[k.toString()] = v);
    }
    final ctx = <String, dynamic>{};
    final rawCtx = kwargs['context'];
    if (rawCtx is Map) {
      rawCtx.forEach((k, v) => ctx[k.toString()] = v);
    }

    final session = await getCurrentSession();
    final all = await _getAllUserCompanyIds(session);
    final selected = session?.companyId ?? await getSelectedCompanyId();
    final active = recordCompanyId ?? selected;

    final allowed = <int>{
      if (active != null) active, // first = the active company
      ...all,
      ...?session?.allowedCompanyIds,
      if (selected != null) selected,
    }.toList();
    if (allowed.isNotEmpty) {
      if (active != null) ctx['company_id'] = active;
      ctx['allowed_company_ids'] = allowed;
    }

    kwargs['context'] = ctx;
    map['kwargs'] = kwargs;
    return callWithSession((client) => client.callKw(map));
  }

  /// Ends the local session.
  ///
  /// Wipes all secure storage (session id and passwords), removes the session,
  /// company selection, last-server and cached-profile keys from
  /// [SharedPreferences], clears the in-memory client and session, stops server
  /// monitoring and fires the session-cleared callback. It does not call the
  /// server's logout endpoint (see [endServerSession]).
  ///
  /// With [keepOtherAccounts] only the active account is signed out: its
  /// session id and session password are deleted, while the saved accounts'
  /// passwords and the last server and database stay.
  static Future<void> logout({bool keepOtherAccounts = false}) async {
    _allUserCompanyIds = null;
    _allUserCompanyIdsKey = null;
    final storage = SecureStorageService.instance;
    if (keepOtherAccounts) {
      await storage.deleteSessionId();
    } else {
      await storage.clearAll();
    }

    final session = _cachedSession ?? await getCurrentSession();
    if (session != null) {
      await storage.deletePassword('session_password_${session.userId}');
      if (keepOtherAccounts) {
        await storage.deletePassword(
          'session_password_username_${session.userLogin}',
        );
      }
    }

    _client = null;
    _cachedSession = null;
    _lastAuthTime = null;

    ConnectivityService.instance.setCurrentServerUrl(null);

    final prefs = await SharedPreferences.getInstance();

    const keysToRemove = [
      'sessionId',
      'userLogin',
      'database',
      'serverUrl',
      'userId',
      'expiresAt',
      'isLoggedIn',
      'selected_company_id',
      'selected_allowed_company_ids',
      'user_profile',
      'user_profile_write_date',
    ];

    for (final key in keysToRemove) {
      await prefs.remove(key);
    }
    if (!keepOtherAccounts) {
      await prefs.remove('lastServerUrl');
      await prefs.remove('lastDatabase');
    }

    _onSessionCleared?.call();
  }

  /// Drops the shared [OdooClient] so the next call builds a new one; the cached
  /// session is kept.
  static void clearClientCache() {
    _client = null;
    _lastAuthTime = null;
  }

  /// The server URL stored by the last successful login (`lastServerUrl`), or `null`.
  static Future<String?> getLastServerUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('lastServerUrl');
  }

  /// The database used by the last successful login; `null` if none.
  static Future<String?> getLastDatabase() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('lastDatabase');
  }

  /// Remembers [serverUrl] and [database] (as `lastServerUrl` and `lastDatabase`) to pre-fill the login form.
  static Future<void> setLastServerInfo({
    required String serverUrl,
    required String database,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('lastServerUrl', serverUrl);
    await prefs.setString('lastDatabase', database);
  }
}
