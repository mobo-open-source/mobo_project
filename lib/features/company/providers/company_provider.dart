import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/odoo_session_manager.dart';

// Using raw maps for companies to avoid model dependency and ensure UI compatibility

/// Tracks the companies available to the current Odoo user, the active company and the set of
/// allowed companies sent as `allowed_company_ids` in RPC context. Caches the list per session and
/// queues a company switch locally when the server cannot be reached.
class CompanyProvider extends ChangeNotifier {
  List<Map<String, dynamic>> _companies = [];
  int? _selectedCompanyId;
  // Multi-company selection for request context (allowed_company_ids)
  List<int> _selectedAllowedCompanyIds = [];
  bool _loading = false;
  bool _switching = false;
  String? _error;

  // initialize() asked to run while one was already in flight; run it again
  // when the current one ends instead of silently dropping the request.
  bool _rerunQueued = false;
  // Backoff retries after a failed load (cold start often happens before the
  // network / session is usable). Cancelled by reset().
  Timer? _retryTimer;
  int _retryAttempt = 0;
  static const _retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 20),
  ];

  static const _cacheKey = 'cached_company_list_v1';

  /// Companies the user may access, as raw maps from Odoo (including `id` and `name`).
  List<Map<String, dynamic>> get companies => _companies;
  /// Id of the active company, or null when none is loaded.
  int? get selectedCompanyId => _selectedCompanyId;
  /// Ids of the companies currently allowed in RPC context; always includes the active company once one is selected.
  List<int> get selectedAllowedCompanyIds => _selectedAllowedCompanyIds;
  /// Whether the company list is being loaded.
  bool get isLoading => _loading;
  /// Whether a company switch is in progress.
  bool get isSwitching => _switching;
  /// Message for the last failed load or switch, or null.
  String? get error => _error;

  /// The entry in [companies] for [selectedCompanyId], or null.
  Map<String, dynamic>? get selectedCompany {
    if (_selectedCompanyId == null) return null;
    try {
      return _companies.firstWhere((c) => c['id'] == _selectedCompanyId);
    } catch (e) {
      return null;
    }
  }

  /// Update the selected allowed companies for RPC context injection.
  /// This does not change the active company; it controls allowed_company_ids.
  /// Update the selected allowed companies for RPC context injection.
  /// This does not change the active company; it controls allowed_company_ids.
  Future<void> setAllowedCompanies(List<int> allowedIds) async {
    // Filter to companies available to the user
    final availableIds = _companies.map((c) => c['id'] as int).toSet();
    final filtered = allowedIds
        .where((id) => availableIds.contains(id))
        .toList();
    // Ensure active company is present
    if (_selectedCompanyId != null && !filtered.contains(_selectedCompanyId)) {
      filtered.add(_selectedCompanyId!);
    }
    _selectedAllowedCompanyIds = filtered;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'selected_allowed_company_ids',
      _selectedAllowedCompanyIds.map((e) => e.toString()).toList(),
    );

    // Update session context
    if (_selectedCompanyId != null) {
      await OdooSessionManager.updateCompanySelection(
        companyId: _selectedCompanyId!,
        allowedCompanyIds: _selectedAllowedCompanyIds,
      );
    }
    notifyListeners();
  }

  String _cacheSessionKey(dynamic session) =>
      '${session.userId}@${session.serverUrl}#${session.database}';

  /// Saves the loaded companies per session, so the next cold start can show
  /// them straight away (and offline) while the real load runs.
  Future<void> _saveCache(dynamic session) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode({
          'session': _cacheSessionKey(session),
          'selected': _selectedCompanyId,
          'companies': _companies,
        }),
      );
    } catch (_) {}
  }

  /// Fills the list from the cache when it belongs to [session].
  Future<void> _restoreCache(dynamic session) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['session'] != _cacheSessionKey(session)) return;
      final list = (data['companies'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (list.isEmpty) return;
      _companies = list;
      _selectedCompanyId ??= data['selected'] as int? ??
          session.selectedCompanyId as int? ??
          list.first['id'] as int?;
    } catch (_) {}
  }

  /// Manual retry (tapping the "No companies" pill).
  Future<void> retry() {
    _retryAttempt = 0;
    return initialize();
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    if (_retryAttempt >= _retryDelays.length) return;
    final delay = _retryDelays[_retryAttempt++];
    _retryTimer = Timer(delay, () {
      if (!_loading) initialize();
    });
  }

  /// Called on logout / account switch so the outgoing account's
  /// companies, selection, and cached state don't leak into the next session.
  void reset() {
    _retryTimer?.cancel();
    _retryAttempt = 0;
    _rerunQueued = false;
    _companies = [];
    _selectedCompanyId = null;
    _selectedAllowedCompanyIds = [];
    _loading = false;
    _switching = false;
    _error = null;
    notifyListeners();
  }

  /// Loads the user's companies and active company from the Odoo session (showing the cached
  /// list first), and retries with backoff on failure. A call made while a load is running is
  /// re-run once the current one finishes.
  Future<void> initialize() async {
    if (_loading) {
      _rerunQueued = true;
      return;
    }
    _retryTimer?.cancel();
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null) {
        // No session -> show local cache if available
        _companies = [];
        _selectedCompanyId = null;
        _loading = false;
        notifyListeners();
        return;
      }

      // Show the last known companies immediately (cold start / offline).
      if (_companies.isEmpty) {
        await _restoreCache(session);
        if (_companies.isNotEmpty) notifyListeners();
      }

      List<int> companyIds = [];
      int? currentCompanyId;
      Map<int, String> companyNames = {};

      // 1) Try to use session info first as it's more accurate for multi-company
      final sessionInfo = await OdooSessionManager.getSessionInfo();
      if (sessionInfo != null) {
        // Always try to get top-level company_id first - it's the most reliable "active" indicator
        if (sessionInfo['company_id'] != null) {
          currentCompanyId = sessionInfo['company_id'] is int 
              ? sessionInfo['company_id'] 
              : int.tryParse(sessionInfo['company_id'].toString());
        }

        // Try to parse user_companies for additional context (Odoo 17/18)
        if (sessionInfo['user_companies'] != null) {
          try {
            final userCompaniesRaw = sessionInfo['user_companies'];
            if (userCompaniesRaw is Map) {
              final allowedRaw = userCompaniesRaw['allowed_companies'];
              if (allowedRaw is Map) {
                for (var entry in allowedRaw.entries) {
                  final id = int.tryParse(entry.key.toString()) ?? -1;
                  if (id > 0) {
                    companyIds.add(id);
                    final companyData = entry.value;
                    if (companyData is Map) {
                      companyNames[id] = companyData['name']?.toString() ?? 'Company $id';
                    }
                  }
                }
              }
              // current_company: [id, name] (fallback if top-level company_id was null)
              if (currentCompanyId == null) {
                final currentRaw = userCompaniesRaw['current_company'];
                if (currentRaw is List && currentRaw.isNotEmpty) {
                  currentCompanyId = currentRaw[0] is int ? currentRaw[0] : int.tryParse(currentRaw[0].toString());
                } else if (currentRaw is int) {
                  currentCompanyId = currentRaw;
                }
              }
            }
          } catch (_) {
            // Intentionally ignored.
          }
        }
        
        if (companyIds.isNotEmpty) {
        }
      }

      if (companyIds.isEmpty) {
        // Fallback to res.users read (original logic)
        final userRes = await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'res.users',
          'method': 'read',
          'args': [
            [session.userId],
            ['company_id', 'company_ids'],
          ],
          'kwargs': {},
        });

        if (userRes is List && userRes.isNotEmpty) {
          final row = userRes.first as Map<String, dynamic>;
          if (row['company_ids'] is List) {
            final raw = row['company_ids'] as List;
            companyIds = raw.whereType<int>().toList();
          }
          if (row['company_id'] is List && (row['company_id'] as List).isNotEmpty) {
            currentCompanyId = (row['company_id'] as List).first as int?;
          }
        }
      }

      if (companyIds.isEmpty) {
        // An empty answer on startup is almost always a failed/partial
        // response, not a user with no companies: keep what we showed from
        // the cache and try again shortly.
        if (_companies.isEmpty) {
          _selectedCompanyId = currentCompanyId;
        }
        _scheduleRetry();
        _loading = false;
        notifyListeners();
        return;
      }

      // If session_info gave us company names, use them directly
      if (companyNames.isNotEmpty) {
        _companies = companyNames.entries
            .map((e) => <String, dynamic>{'id': e.key, 'name': e.value})
            .toList()
          ..sort((a, b) => (a['name'] as String).compareTo(b['name'] as String));
      } else {
        // Fallback: fetch from res.company
        final companiesRes = await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'res.company',
          'method': 'search_read',
          'args': [
            [
              ['id', 'in', companyIds],
            ],
          ],
          'kwargs': {
            'fields': ['id', 'name'],
            'order': 'name asc',
          },
        });

        final serverCompanies = (companiesRes is List)
            ? companiesRes.cast<Map<String, dynamic>>()
            : <Map<String, dynamic>>[];

        _companies = serverCompanies;
      }

      // Restore selection from SharedPreferences and ensure invariants
      final prefs = await SharedPreferences.getInstance();
      final restoredId = prefs.getInt('selected_company_id');
      final pendingId = prefs.getInt('pending_company_id');
      final restoredAllowed =
          prefs
              .getStringList('selected_allowed_company_ids')
              ?.map((e) => int.tryParse(e) ?? -1)
              .where((e) => e > 0)
              .toList() ??
          [];

      // Selected company precedence: pending -> server current -> restored -> first
      int? desiredId =
          pendingId ?? currentCompanyId ?? restoredId ?? (companyIds.isNotEmpty ? companyIds.first : null);
      _selectedCompanyId = desiredId;

      // Allowed companies matching server-side session:
      // We prioritize the server's CURRENT active company as the ONLY marked one by default to avoid over-selection.
      if (currentCompanyId != null) {
        _selectedAllowedCompanyIds = [currentCompanyId];
      } else {
        // Fallback: If server didn't give a current, use first available or restored
        final restoredValid = restoredAllowed.where((id) => companyIds.contains(id)).toList();
        List<int> defaultAllowed = (companyIds.isNotEmpty) ? [companyIds.first] : [];
        _selectedAllowedCompanyIds = restoredValid.isNotEmpty ? restoredValid : defaultAllowed;
      }
      

      // Enforce invariants: ensure we always have a valid selected company.
      if (_selectedCompanyId == null || !companyIds.contains(_selectedCompanyId)) {
        if (companyIds.isNotEmpty) {
          _selectedCompanyId = companyIds.first;
        }
      }

      // Ensure allowed list includes the active company and persist immediately
      if (_selectedCompanyId != null && !_selectedAllowedCompanyIds.contains(_selectedCompanyId)) {
        _selectedAllowedCompanyIds = [..._selectedAllowedCompanyIds, _selectedCompanyId!];
      }

      // Ensure local session and prefs match our finalized decision
      if (_selectedCompanyId != null) {
        final prefs2 = await SharedPreferences.getInstance();
        await prefs2.setInt('selected_company_id', _selectedCompanyId!);
        await prefs2.setStringList(
          'selected_allowed_company_ids',
          _selectedAllowedCompanyIds.map((e) => e.toString()).toList(),
        );

        await OdooSessionManager.updateCompanySelection(
          companyId: _selectedCompanyId!,
          allowedCompanyIds: _selectedAllowedCompanyIds,
        );
      }

      _retryAttempt = 0;
      _error = null;
      await _saveCache(session);

      // Try to apply pending switch online if it wasn't already matched by server
      if (pendingId != null && companyIds.contains(pendingId) && pendingId != currentCompanyId) {
        try {
          List<int> pendingAllowed = _selectedAllowedCompanyIds;
          if (!pendingAllowed.contains(pendingId)) {
            pendingAllowed = [...pendingAllowed, pendingId];
          }
          await _applyCompanyOnServer(session.userId, pendingId, pendingAllowed);
          await OdooSessionManager.updateCompanySelection(
            companyId: pendingId,
            allowedCompanyIds: pendingAllowed,
          );
          await OdooSessionManager.refreshSessionInfo();
          await (await SharedPreferences.getInstance()).remove('pending_company_id');
        } catch (_) {}
      }
    } catch (e) {
      // Network/API failed -> fallback to local DB
      try {
        if (_companies.isEmpty) {
          _error = e.toString();
        }
      } catch (_) {
        _error = e.toString();
      }
      _scheduleRetry();
    } finally {
      _loading = false;
      notifyListeners();
      if (_rerunQueued) {
        _rerunQueued = false;
        unawaited(initialize());
      }
    }
  }

  /// Refresh only the companies list from the server/cache without altering
  /// current selection or allowed companies. Use after switching company to
  /// avoid race conditions that reset selection.
  Future<void> refreshCompaniesList() async {
    _loading = true;
    notifyListeners();

    try {
      // Try server first
      final list = await OdooSessionManager.getAllowedCompaniesList();
      if (list.isNotEmpty) {
        _companies = list;

      } else {
        // Fallback to local cache

      }
    } catch (_) {
      // Fallback to local cache on any error
      try {
      } catch (_) {}
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Makes [companyId] the active company, writing it to the user record on the server and
  /// updating the local session context. Returns true if applied on the server, false if it was
  /// only queued locally (e.g. offline) or failed.
  Future<bool> switchCompany(int companyId) async {

    if (_selectedCompanyId == companyId) return true;
    bool appliedImmediately = false;
    try {
      _switching = true;
      _error = null;
      notifyListeners();
      final session = await OdooSessionManager.getCurrentSession();
      if (session == null) {
        // Persist as pending and as selected for local context injection
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('selected_company_id', companyId);
        await prefs.setInt('pending_company_id', companyId);
        _selectedCompanyId = companyId;
        // Ensure active company is part of allowed selection
        if (!_selectedAllowedCompanyIds.contains(companyId)) {
          _selectedAllowedCompanyIds = [
            ..._selectedAllowedCompanyIds,
            companyId,
          ];
          await prefs.setStringList(
            'selected_allowed_company_ids',
            _selectedAllowedCompanyIds.map((e) => e.toString()).toList(),
          );
        }
        notifyListeners();
        return false;
      }

      try {
        // Build the final allowed list: current allowed + new active company
        List<int> finalAllowed = [..._selectedAllowedCompanyIds];
        if (!finalAllowed.contains(companyId)) {
          finalAllowed.add(companyId);
        }
        // Write both company_id and company_ids (allowed list) to the backend
        await _applyCompanyOnServer(session.userId, companyId, finalAllowed);
        // Update local session context to match what we just wrote
        await OdooSessionManager.updateCompanySelection(
          companyId: companyId,
          allowedCompanyIds: finalAllowed,
        );
        // Refresh session info (lightweight - no re-auth) to pick up server changes
        await OdooSessionManager.refreshSessionInfo();
        appliedImmediately = true;
        // Clear any previous pending
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('pending_company_id');
      } catch (_) {
        // Queue as pending if failed (likely offline)
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt('pending_company_id', companyId);
        appliedImmediately = false;
        // Update local session selection for offline context injection
        List<int> allowed = _selectedAllowedCompanyIds;
        if (!allowed.contains(companyId)) {
          allowed = [...allowed, companyId];
        }
        await OdooSessionManager.updateCompanySelection(
          companyId: companyId,
          allowedCompanyIds: allowed,
        );
      }

      // Persist selection for context injection regardless of server status
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('selected_company_id', companyId);
      // Ensure active company is included in allowed selection
      if (!_selectedAllowedCompanyIds.contains(companyId)) {
        _selectedAllowedCompanyIds = [..._selectedAllowedCompanyIds, companyId];
      }
      await prefs.setStringList(
        'selected_allowed_company_ids',
        _selectedAllowedCompanyIds.map((e) => e.toString()).toList(),
      );

      // Update local selection and notify
      _selectedCompanyId = companyId;
      notifyListeners();

      // Refresh companies list without touching current selection
      await refreshCompaniesList();
      return appliedImmediately;
    } catch (e) {
      _error = e.toString();
      notifyListeners();
      return false;
    } finally {
      _switching = false;
      notifyListeners();
    }
  }

  Future<void> _applyCompanyOnServer(
      int userId, int companyId, List<int> allowedIds) async {
    // Ensure the active company is always in the allowed list
    await OdooSessionManager.safeCallKwWithoutCompany({
      'model': 'res.users',
      'method': 'write',
      'args': [
        [userId],
        {
          'company_id': companyId,
          // IMPORTANT: We NO LONGER write to 'company_ids' here.
          // 'company_ids' controls a user's PERMANENT access to companies.
          // Session selection is handled by passing 'allowed_company_ids' in the context.
        },
      ],
      'kwargs': {},
    });
  }

  /// Toggle a company in the allowed companies list
  /// The active company cannot be removed from allowed companies
  Future<void> toggleAllowedCompany(int companyId) async {
    if (_selectedAllowedCompanyIds.contains(companyId)) {
      // Cannot remove active company from allowed companies
      if (companyId == _selectedCompanyId) {
        return;
      }
      _selectedAllowedCompanyIds = _selectedAllowedCompanyIds
          .where((id) => id != companyId)
          .toList();
    } else {
      _selectedAllowedCompanyIds = [..._selectedAllowedCompanyIds, companyId];
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'selected_allowed_company_ids',
      _selectedAllowedCompanyIds.map((e) => e.toString()).toList(),
    );

    // Update session context
    if (_selectedCompanyId != null) {
      await OdooSessionManager.updateCompanySelection(
        companyId: _selectedCompanyId!,
        allowedCompanyIds: _selectedAllowedCompanyIds,
      );
    }

    notifyListeners();
  }

  /// Select all available companies as allowed companies
  Future<void> selectAllCompanies() async {
    final allIds = _companies.map((c) => c['id'] as int).toList();
    await setAllowedCompanies(allIds);
  }

  /// Deselect all companies except the active company
  Future<void> deselectAllCompanies() async {
    if (_selectedCompanyId != null) {
      await setAllowedCompanies([_selectedCompanyId!]);
    }
  }

  /// Check if a company is in the allowed companies list
  bool isCompanyAllowed(int companyId) {
    return _selectedAllowedCompanyIds.contains(companyId);
  }
}
