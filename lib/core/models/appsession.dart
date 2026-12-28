import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/secure_storage_service.dart';

/// Extended session model with app-specific metadata
class AppSessionData {
  /// The underlying `odoo_rpc` session (session id, user, company, server version).
  final OdooSession odooSession;
  /// The user's password, kept so the session can be silently re-authenticated.
  final String password;
  /// Base URL of the Odoo server, including the scheme.
  final String serverUrl;
  /// Name of the Odoo database this session belongs to.
  final String database;
  /// When the session is considered expired, or null if it has no known expiry.
  final DateTime? expiresAt;
  /// Company the user switched to, or null to use the session's default company.
  final int? selectedCompanyId;
  /// Ids of the companies the user has enabled for this session.
  final List<int> allowedCompanyIds;
  /// Flag persisted with the session; not read elsewhere in this app.
  final bool isStockUser;

  const AppSessionData({
    required this.odooSession,
    required this.password,
    required this.serverUrl,
    required this.database,
    this.expiresAt,
    this.selectedCompanyId,
    this.allowedCompanyIds = const [],
    this.isStockUser = false,
  });

  /// Whether [expiresAt] is set and already in the past.
  bool get isExpired =>
      expiresAt != null ? DateTime.now().isAfter(expiresAt!) : false;

  String get userLogin => odooSession.userLogin;
  int get userId => odooSession.userId;
  String get sessionId => odooSession.id;
  /// The active company: [selectedCompanyId] if set, otherwise the session's own.
  int get companyId => selectedCompanyId ?? odooSession.companyId;

  /// Returns a copy with the given fields replaced.
  AppSessionData copyWith({
    OdooSession? odooSession,
    String? password,
    String? serverUrl,
    String? database,
    DateTime? expiresAt,
    int? selectedCompanyId,
    List<int>? allowedCompanyIds,
    bool? isStockUser,
  }) {
    return AppSessionData(
      odooSession: odooSession ?? this.odooSession,
      password: password ?? this.password,
      serverUrl: serverUrl ?? this.serverUrl,
      database: database ?? this.database,
      expiresAt: expiresAt ?? this.expiresAt,
      selectedCompanyId: selectedCompanyId ?? this.selectedCompanyId,
      allowedCompanyIds: allowedCompanyIds ?? this.allowedCompanyIds,
      isStockUser: isStockUser ?? this.isStockUser,
    );
  }

  /// Persists the session. Non-secret fields go to [SharedPreferences]; the session
  /// id and password go to [SecureStorageService].
  Future<void> saveToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    // The session id is a bearer credential: keep it in secure storage, and
    // drop any copy an older version left in SharedPreferences.
    await SecureStorageService.instance.writeSessionId(odooSession.id);
    await prefs.remove('sessionId');
    await prefs.setString('userLogin', odooSession.userLogin);
    await prefs.setString('database', database);
    await prefs.setString('serverUrl', serverUrl);
    await prefs.setInt('userId', odooSession.userId);
    await prefs.setBool('isStockUser', isStockUser);
    // Persist the real server version so a restored session doesn't have to
    // guess it (it used to be hard-coded to '16', which made Odoo 17–20
    // servers be treated as legacy).
    if (odooSession.serverVersion.isNotEmpty) {
      await prefs.setString('serverVersion', odooSession.serverVersion);
    }

    if (expiresAt != null) {
      await prefs.setString('expiresAt', expiresAt!.toIso8601String());
    } else {
      await prefs.remove('expiresAt');
    }

    if (selectedCompanyId != null) {
      await prefs.setInt('selected_company_id', selectedCompanyId!);
    } else {
      await prefs.remove('selected_company_id');
    }

    await prefs.setStringList(
      'selected_allowed_company_ids',
      allowedCompanyIds.map((e) => e.toString()).toList(),
    );
    await prefs.setBool('isLoggedIn', true);

    // Store password in secure storage
    await SecureStorageService.instance.storePassword(
      'session_password_username_${odooSession.userLogin}',
      password,
    );
    await SecureStorageService.instance.storePassword(
      'session_password_${odooSession.userId}',
      password,
    );
  }

  /// Restores the session saved by [saveToPrefs], or returns null when the user is
  /// not logged in or required values (including the stored password) are missing.
  /// The restored [OdooSession] is minimal; the full details are refreshed on the
  /// next authentication.
  static Future<AppSessionData?> fromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final isLoggedIn = prefs.getBool('isLoggedIn') ?? false;
    if (!isLoggedIn) return null;

    String? sessionId = await SecureStorageService.instance.readSessionId();
    if (sessionId == null || sessionId.isEmpty) {
      // One-time migration from an older version that kept it in prefs.
      final legacy = prefs.getString('sessionId');
      if (legacy != null && legacy.isNotEmpty) {
        sessionId = legacy;
        await SecureStorageService.instance.writeSessionId(legacy);
      }
    }
    await prefs.remove('sessionId');
    final userLogin = prefs.getString('userLogin');
    final database = prefs.getString('database');
    String? serverUrl = prefs.getString('serverUrl');
    final userId = prefs.getInt('userId');
    final isStockUser = prefs.getBool('isStockUser') ?? false;

    if ([sessionId, userLogin, database, serverUrl, userId].contains(null) || userId == 0) {
      return null;
    }

    serverUrl = serverUrl!.trim();
    if (!serverUrl.startsWith('http://') && !serverUrl.startsWith('https://')) {
      serverUrl = 'https://$serverUrl';
    }

    // Load password from secure storage
    String? password = await SecureStorageService.instance.getPassword(
      'session_password_username_$userLogin',
    );
    if (password == null || password.isEmpty) {
      password = await SecureStorageService.instance.getPassword(
        'session_password_$userId',
      );
    }
    if (password == null || password.isEmpty) return null;

    DateTime? expiresAt;
    final expiresAtStr = prefs.getString('expiresAt');
    if (expiresAtStr != null && expiresAtStr.isNotEmpty) {
      try {
        expiresAt = DateTime.parse(expiresAtStr);
      } catch (_) {}
    }

    int? companyId;
    if (prefs.containsKey('selected_company_id')) {
      companyId = prefs.getInt('selected_company_id');
    }

    final allowedRaw =
        prefs.getStringList('selected_allowed_company_ids') ?? const [];
    final allowed = allowedRaw
        .map((e) => int.tryParse(e) ?? -1)
        .where((e) => e > 0)
        .toList();

    // Create a minimal OdooSession from stored data
    final odooSession = OdooSession(
      id: sessionId!,
      userId: userId!,
      partnerId: 0, // Will be updated on next auth
      companyId: companyId ?? 0,
      allowedCompanies: [],
      userLogin: userLogin!,
      userName: '',
      userLang: 'en_US',
      userTz: 'UTC',
      isSystem: false,
      dbName: database!,
      // Empty = unknown; OdooSessionManager refreshes it from the server.
      serverVersion: prefs.getString('serverVersion') ?? '',
    );

    return AppSessionData(
      odooSession: odooSession,
      password: password,
      serverUrl: serverUrl,
      database: database,
      expiresAt: expiresAt,
      selectedCompanyId: companyId,
      allowedCompanyIds: allowed,
      isStockUser: isStockUser,
    );
  }
}
