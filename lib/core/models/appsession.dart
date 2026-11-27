import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/secure_storage_service.dart';

/// Extended session model with app-specific metadata
class AppSessionData {
  final OdooSession odooSession;
  final String password;
  final String serverUrl;
  final String database;
  final DateTime? expiresAt;
  final int? selectedCompanyId;
  final List<int> allowedCompanyIds;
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

  bool get isExpired =>
      expiresAt != null ? DateTime.now().isAfter(expiresAt!) : false;

  String get userLogin => odooSession.userLogin;
  int get userId => odooSession.userId;
  String get sessionId => odooSession.id;
  int get companyId => selectedCompanyId ?? odooSession.companyId;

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

  Future<void> saveToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('sessionId', odooSession.id);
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

  static Future<AppSessionData?> fromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final isLoggedIn = prefs.getBool('isLoggedIn') ?? false;
    if (!isLoggedIn) return null;

    final sessionId = prefs.getString('sessionId');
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
