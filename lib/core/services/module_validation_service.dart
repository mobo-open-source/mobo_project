import 'package:shared_preferences/shared_preferences.dart';
import './odoo_session_manager.dart';

/// Service to validate that required Odoo modules are installed
class ModuleValidationService {
  ModuleValidationService._();
  /// The shared singleton instance.
  static final ModuleValidationService instance = ModuleValidationService._();

  static const String _cacheKeyPrefix = 'module_validation_';
  static const Duration _cacheValidDuration = Duration(hours: 24);

  String _getCacheKey(String serverUrl, String suffix) {
    // Normalize URL: trim, lowercase, remove trailing slash
    String normalized = serverUrl.trim().toLowerCase();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return '${_cacheKeyPrefix}${suffix}_$normalized';
  }

  /// Check if required modules are installed
  /// Returns a map of module names to installation status
  ///
  /// Keys are the technical module names `project` and `hr_timesheet`. Results
  /// are cached in [SharedPreferences] per server URL for 24 hours; pass
  /// [forceRefresh] to bypass the cache. A module that cannot be checked (for
  /// example a user without access to `ir.module.module`) is assumed installed.
  /// Returns an empty map if the check fails entirely.
  Future<Map<String, bool>> validateRequiredModules({
    bool forceRefresh = false,
  }) async {
    final session = await OdooSessionManager.getCurrentSession();
    final serverUrl = session?.serverUrl ?? '';

    /// Check cache first
    if (!forceRefresh && serverUrl.isNotEmpty) {
      final cached = await _loadCachedStatus(serverUrl);
      if (cached != null) {
        return cached;
      }
    }

    final results = <String, bool>{};

    try {
      final client = await OdooSessionManager.getClientEnsured();

      /// Check for Project module
      final projectInstalled = await _checkModule(client, 'project');
      results['project'] = projectInstalled;

      /// Check for Timesheet module
      final timesheetInstalled = await _checkModule(client, 'hr_timesheet');
      results['hr_timesheet'] = timesheetInstalled;

      /// Cache the results
      if (serverUrl.isNotEmpty) {
        await _cacheStatus(serverUrl, results);
      }

      return results;
    } catch (e) {
      /// Return empty map on error - let individual features handle it
      return {};
    }
  }

  /// Check if a specific module is installed
  Future<bool> _checkModule(dynamic client, String moduleName) async {
    try {
      /// Try to check if the module exists by querying ir.module.module
      final result = await client.callKw({
        'model': 'ir.module.module',
        'method': 'search_count',
        'args': [
          [
            ['name', '=', moduleName],
            // An administrator may be upgrading it right now.
            [
              'state',
              'in',
              ['installed', 'to upgrade'],
            ],
          ],
        ],
        'kwargs': {},
      });

      return (result as int) > 0;
    } catch (e) {
      // Can't check (e.g. non-admin user lacks access to ir.module.module) —
      // assume installed so we don't block login when modules are actually present.
      return true;
    }
  }

  /// Check if Project module is installed
  ///
  /// Uses [validateRequiredModules]; `false` if the result has no `project` entry.
  Future<bool> isProjectInstalled({bool forceRefresh = false}) async {
    final status = await validateRequiredModules(forceRefresh: forceRefresh);
    return status['project'] ?? false;
  }

  /// Get a user-friendly message about missing modules
  ///
  /// Returns an empty string when [moduleStatus] reports nothing missing.
  String getMissingModulesMessage(Map<String, bool> moduleStatus) {
    final missing = <String>[];

    if (moduleStatus['project'] == false) {
      missing.add('Project');
    }
    if (moduleStatus['hr_timesheet'] == false) {
      missing.add('Timesheet (hr_timesheet)');
    }

    if (missing.isEmpty) {
      return '';
    }

    final modules = missing.join(', ');
    return 'The following required modules are not installed on your Odoo server: $modules.\n\n'
        'This app requires the Project module to function properly. '
        'Please contact your administrator to install the required modules.';
  }

  /// Load cached module status
  Future<Map<String, bool>?> _loadCachedStatus(String serverUrl) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastCheckKey = _getCacheKey(serverUrl, 'last_check');
      final lastCheckStr = prefs.getString(lastCheckKey);

      if (lastCheckStr != null) {
        final lastCheck = DateTime.parse(lastCheckStr);
        final now = DateTime.now();

        /// Check if cache is still valid
        if (now.difference(lastCheck) < _cacheValidDuration) {
          final statusKey = _getCacheKey(serverUrl, 'status');
          final statusStr = prefs.getString(statusKey);
          if (statusStr != null) {
            /// Parse the cached status
            final parts = statusStr.split(',');
            final status = <String, bool>{};
            for (final part in parts) {
              final kv = part.split(':');
              if (kv.length == 2) {
                status[kv[0]] = kv[1] == 'true';
              }
            }
            return status;
          }
        }
      }
    } catch (e) {}
    return null;
  }

  /// Cache module status
  Future<void> _cacheStatus(String serverUrl, Map<String, bool> status) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      /// Convert map to string for storage
      final statusStr = status.entries
          .map((e) => '${e.key}:${e.value}')
          .join(',');

      await prefs.setString(_getCacheKey(serverUrl, 'status'), statusStr);
      await prefs.setString(
        _getCacheKey(serverUrl, 'last_check'),
        DateTime.now().toIso8601String(),
      );
    } catch (e) {}
  }

  /// Clear cached module status for [serverUrl], or for all servers if it is
  /// null or empty. Errors are ignored.
  Future<void> clearCache({String? serverUrl}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (serverUrl != null && serverUrl.isNotEmpty) {
        await prefs.remove(_getCacheKey(serverUrl, 'status'));
        await prefs.remove(_getCacheKey(serverUrl, 'last_check'));
      } else {
        // Find all keys starting with prefix and remove them
        final keys = prefs.getKeys().where((k) => k.startsWith(_cacheKeyPrefix));
        for (final k in keys) {
          await prefs.remove(k);
        }
      }
    } catch (e) {}
  }
}
