import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/utils/odoo_version_util.dart';
import '../model/timesheet_model.dart';
import '../services/offline_timesheet_service.dart';
import '../services/gps_tracking_service.dart';
import 'package:mobo_project/core/services/review_service.dart';
import 'package:mobo_project/core/services/hive_service.dart';
import '../../project/widgets/exctract_error.dart';

/// State holder for timesheets and the active work timer: loads and pages timesheet lines from Odoo,
/// runs the start/pause/resume/stop timer (persisted across restarts), creates/updates/deletes lines,
/// and queues entries locally while offline until they can be synced.
class TimesheetProvider with ChangeNotifier, WidgetsBindingObserver {
  TimesheetProvider() {
    WidgetsBinding.instance.addObserver(this);
    // Auto-resync when connectivity is restored
    _connectivitySub = ConnectivityService.instance.onInternetChanged.listen((isOnline) {
      if (isOnline && _isOfflineMode) {
        fetchTimesheets(forceRefresh: true);
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _connectivitySub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _handleAppResume();
    }
  }

  void _handleAppResume() {
    if (_timerStartTime != null && _stopwatch != null && !_isPaused) {
      // Fold the elapsed time accumulated during background into
      // _accumulatedDuration and start a fresh Stopwatch from 0.
      // Then re-save state with the new lastResumeTime so that a subsequent
      // kill-from-background also restores correctly.
      _accumulatedDuration = currentDuration;
      _stopwatch = Stopwatch()..start();

      // Periodic timer might have been killed in background, restart it
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (_stopwatch != null) {
          _currentDuration = currentDuration;
          notifyListeners();
        } else {
          timer.cancel();
        }
      });

      // Persist updated accumulated + fresh lastResumeTime (fire-and-forget)
      OfflineTimesheetService.instance.saveTimerState(
        projectId: _activeProjectId!,
        taskId: _activeTaskId,
        projectName: _activeProjectName,
        taskName: _activeTaskName,
        startTime: _timerStartTime!,
        latitude: _startLatitude,
        longitude: _startLongitude,
        locationAddress: _startLocationAddress,
        isPaused: false,
        accumulatedSeconds: _accumulatedDuration.inSeconds,
        lastResumeTime: DateTime.now(),
      );

      notifyListeners();
    }
  }

  List<TimesheetModel> _timesheets = [];
  List<TimesheetModel> _pendingTimesheets = [];
  bool _isLoading = false;
  String? _errorMessage;
  bool _isOfflineMode = false;
  StreamSubscription<bool>? _connectivitySub;

  // Dashboard-specific state — isolated from TimesheetListScreen's _timesheets / _isLoading
  List<TimesheetModel> _dashboardTimesheets = [];
  bool _isDashboardTimesheetsLoading = false;

  int _currentPage = 0;
  int _itemsPerPage = 40;
  int _totalCount = 0;

  // Bumped by every fetchTimesheets() call (once it's actually committed to
  // running, past the `_isLoading` guard) so a superseded call — e.g. a
  // second forceRefresh:true request fired before the first one's response
  // lands, like a rapid double-tap on Next — can't overwrite state with a
  // stale response. Mirrors ProjectProvider/TaskProvider's equivalent
  // token/generation guard, which this provider previously had none of.
  int _fetchToken = 0;

  String _searchQuery = '';
  /// Active list filters, keyed by filter id (e.g. `filter_this_week`); applied by [fetchTimesheets].
  Map<String, dynamic> selectedFilters = {};
  /// Currently selected group-by key for the timesheet list, or null for none.
  String? selectedGroupBy;

  // Some Odoo instances (e.g. Odoo 19 without the custom status module) do
  // not expose a `status` field on account.analytic.line. We probe the
  // server's field catalog via `fields_get` on first use and cache the
  // answer for the session. `null` means "not probed yet"; reads default
  // to assuming status is present until the probe resolves.
  static bool? _statusFieldSupported;
  static Future<bool>? _statusProbeInFlight;

  /// Whether the server's `account.analytic.line` model has a `status`
  /// field. Returns a best-effort synchronous answer: `true` until the
  /// probe resolves, then the probed truth. Callers that need a guaranteed
  /// fresh answer should await [isStatusFieldSupported] instead.
  static bool get statusFieldSupported => _statusFieldSupported ?? true;

  /// Probes `fields_get` on `account.analytic.line` to determine whether
  /// `status` exists on this server. Cached for the session; concurrent
  /// callers share the in-flight future.
  static Future<bool> isStatusFieldSupported() {
    if (_statusFieldSupported != null) {
      return Future.value(_statusFieldSupported);
    }
    return _statusProbeInFlight ??= _probeStatusField();
  }

  static Future<bool> _probeStatusField() async {
    try {
      // Ask for the full field catalog and look for `status`. Passing an
      // empty allfields list makes Odoo return every field; asking for
      // a specific field on a model that doesn't have it can return an
      // empty dict on some versions and an error on others — the full
      // catalog is unambiguous.
      final result = await OdooSessionManager.safeCallKw({
        'model': 'account.analytic.line',
        'method': 'fields_get',
        'args': [],
        'kwargs': {
          'attributes': ['type'],
        },
      });
      final supported = result is Map && result.containsKey('status');
      _statusFieldSupported = supported;
      return supported;
    } catch (e) {
      // If the probe itself fails, default to "unsupported" — losing the
      // optional status column is harmless, but including it on a server
      // that doesn't have it crashes every read. Cache the answer so the
      // next call doesn't re-probe.
      _statusFieldSupported = false;
      return false;
    } finally {
      _statusProbeInFlight = null;
    }
  }

  static bool _isInvalidStatusFieldError(Object e) {
    final msg = e.toString();
    return msg.contains("Invalid field 'status'") ||
        msg.contains('Invalid field "status"');
  }

  /// Forgets the cached `status` field probe so it is re-detected on the next RPC call.
  static void resetStatusFieldSupport() {
    _statusFieldSupported = null;
    _statusProbeInFlight = null;
  }

  // Caches a project's analytic account id. Odoo's account.analytic.line
  // requires an analytic account; when the project's account isn't auto-
  // derived (Odoo 19 in particular), we have to send it explicitly or the
  // create call fails with "At least one analytic account must be set".
  static final Map<int, int?> _projectAccountCache = {};

  /// Returns the analytic account id linked to [projectId]. If the project
  /// has no analytic account, creates one on the fly (named after the
  /// project) and links it back to the project. Tries `account_id` (Odoo
  /// 17+) first, then `analytic_account_id` (Odoo 16). Cached per session.
  static Future<int?> resolveProjectAccountId(int projectId) async {
    if (_projectAccountCache.containsKey(projectId)) {
      return _projectAccountCache[projectId];
    }
    String? accountFieldName;
    for (final fieldName in const ['account_id', 'analytic_account_id']) {
      try {
        final result = await OdooSessionManager.safeCallKw({
          'model': 'project.project',
          'method': 'read',
          'args': [
            [projectId],
            [fieldName],
          ],
          'kwargs': {},
        });
        if (result is List && result.isNotEmpty) {
          accountFieldName = fieldName;
          final value = result.first[fieldName];
          if (value is List && value.isNotEmpty) {
            final id = value[0] as int;
            _projectAccountCache[projectId] = id;
            return id;
          }
          // Field exists but is unset on this project — fall through to
          // create-and-link below.
          break;
        }
      } catch (_) {
        // Field doesn't exist on this server version; try the next name.
      }
    }

    final created = await _ensureProjectAccount(projectId, accountFieldName);
    _projectAccountCache[projectId] = created;
    return created;
  }

  /// Creates an analytic account for [projectId] and links it back via
  /// [accountFieldName] (whichever of `account_id`/`analytic_account_id`
  /// the server exposes). Returns the new account id, or null if creation
  /// failed (e.g. insufficient permissions or missing required fields).
  static Future<int?> _ensureProjectAccount(
    int projectId,
    String? accountFieldName,
  ) async {
    try {
      final readResult = await OdooSessionManager.safeCallKw({
        'model': 'project.project',
        'method': 'read',
        'args': [
          [projectId],
          ['name', 'company_id'],
        ],
        'kwargs': {},
      });
      if (readResult is! List || readResult.isEmpty) return null;
      final projectName =
          readResult.first['name']?.toString() ?? 'Project $projectId';
      final companyVal = readResult.first['company_id'];
      final companyId = companyVal is List && companyVal.isNotEmpty
          ? companyVal[0] as int
          : null;

      // Odoo 17+ requires plan_id on account.analytic.account; Odoo 16
      // doesn't have analytic plans. Probe and use whatever's available.
      int? planId;
      try {
        final planIds = await OdooSessionManager.safeCallKw({
          'model': 'account.analytic.plan',
          'method': 'search',
          'args': [[]],
          'kwargs': {'limit': 1},
        });
        if (planIds is List && planIds.isNotEmpty) {
          planId = planIds.first as int;
        }
      } catch (_) {
        // analytic.plan model absent (Odoo 16); plan_id is unnecessary.
      }

      final accountValues = <String, dynamic>{
        'name': projectName,
        if (planId != null) 'plan_id': planId,
        if (companyId != null) 'company_id': companyId,
      };
      final newAccountId = await OdooSessionManager.safeCallKw({
        'model': 'account.analytic.account',
        'method': 'create',
        'args': [accountValues],
        'kwargs': {},
      });
      if (newAccountId is! int) return null;

      // Link back to the project. Try the detected field name first, then
      // fall back to either name if the detection didn't pin one down.
      final candidates = <String>[
        if (accountFieldName != null) accountFieldName,
        'account_id',
        'analytic_account_id',
      ];
      for (final field in candidates) {
        try {
          await OdooSessionManager.safeCallKw({
            'model': 'project.project',
            'method': 'write',
            'args': [
              [projectId],
              {field: newAccountId},
            ],
            'kwargs': {},
          });
          break;
        } catch (_) {
          // Wrong field name on this server version; try the next.
        }
      }

      return newAccountId;
    } catch (e) {
      return null;
    }
  }

  // Timer related state
  Stopwatch? _stopwatch;
  Timer? _timer;
  Duration _currentDuration = Duration.zero;
  Duration _accumulatedDuration = Duration.zero;
  bool _isPaused = false;
  int? _activeTaskId;
  int? _activeProjectId;
  String? _activeProjectName;
  String? _activeTaskName;
  DateTime? _timerStartTime;

  // GPS state
  double? _startLatitude;
  double? _startLongitude;
  String? _startLocationAddress;
  double? _stopLatitude;
  double? _stopLongitude;
  String? _stopLocationAddress;
  bool _gpsEnabled = true;

  // Daily/Weekly summary
  Map<String, double> _dailySummary = {};
  Map<String, double> _weeklySummary = {};

  // True only during a user-initiated refresh (same-tab tap / pull-to-refresh).
  // Shows the shimmer placeholder even when cached timesheets are already on
  // screen, without affecting silent background refreshes.
  bool _isRefreshing = false;
  /// Whether a user-initiated refresh is in progress (shows the shimmer even over cached data).
  bool get isRefreshing => _isRefreshing;

  // True when the last unfiltered load returned no timesheets: the UI then
  // shows the "no data" screen straight away instead of flashing a skeleton.
  bool _lastLoadEmpty = false;
  /// Whether the last unfiltered load returned no timesheets, so the empty state can show immediately.
  bool get isKnownEmpty =>
      _lastLoadEmpty &&
      _errorMessage == null &&
      _searchQuery.isEmpty &&
      selectedFilters.isEmpty;

  // Getters
  /// Timesheets loaded from Odoo for the current page (excludes pending offline entries).
  List<TimesheetModel> get timesheets => _timesheets;
  /// Entries saved locally that have not yet synced to Odoo.
  List<TimesheetModel> get pendingTimesheets => _pendingTimesheets;
  /// Whether a list fetch or save is in progress.
  bool get isLoading => _isLoading;
  /// Message for the last failed operation, or null.
  String? get errorMessage => _errorMessage;
  /// Elapsed time of the active timer, including time accumulated before the last pause or restart.
  Duration get currentDuration => _accumulatedDuration + (_stopwatch?.elapsed ?? Duration.zero);
  /// Whether the timer is actively counting (false when paused or not started).
  bool get isTimerRunning => _stopwatch?.isRunning ?? false;
  /// Whether the active timer is paused.
  bool get isPaused => _isPaused;
  /// True when a timer session exists — either actively running OR paused.
  /// Use this (not [isTimerRunning]) when deciding whether to show the
  /// "save previous timer" switch dialog before starting a new one.
  bool get isTimerActive => _stopwatch != null;
  /// Task id of the active timer, if any.
  int? get activeTaskId => _activeTaskId;
  /// Project id of the active timer, if any.
  int? get activeProjectId => _activeProjectId;
  /// Project name of the active timer, if any.
  String? get activeProjectName => _activeProjectName;
  /// Task name of the active timer, if any.
  String? get activeTaskName => _activeTaskName;
  /// When the active timer was first started.
  DateTime? get timerStartTime => _timerStartTime;
  /// Whether the last fetch failed for lack of connectivity and the list is served from cache.
  bool get isOfflineMode => _isOfflineMode;
  /// Whether GPS location is recorded when the timer starts and stops.
  bool get gpsEnabled => _gpsEnabled;
  /// Number of entries waiting to be synced.
  int get pendingCount => _pendingTimesheets.length;
  /// Hours per day, keyed by `yyyy-MM-dd`.
  Map<String, double> get dailySummary => _dailySummary;
  /// Weekly hours map; currently never populated (see [weeklyHours] for the week total).
  Map<String, double> get weeklySummary => _weeklySummary;

  /// Zero-based index of the current list page.
  int get currentPage => _currentPage;
  /// Number of timesheets fetched per page.
  int get itemsPerPage => _itemsPerPage;
  /// Total number of server-side timesheets matching the current search and filters.
  int get totalCount => _totalCount;
  /// Number of entries currently shown (pending plus loaded).
  int get displayedCount => allTimesheets.length;

  /// Latitude recorded when the timer started, if available.
  double? get startLatitude => _startLatitude;
  /// Longitude recorded when the timer started, if available.
  double? get startLongitude => _startLongitude;
  /// Display string for the start location, if available.
  String? get startLocationAddress => _startLocationAddress;
  /// Latitude recorded when the timer stopped, if available.
  double? get stopLatitude => _stopLatitude;
  /// Longitude recorded when the timer stopped, if available.
  double? get stopLongitude => _stopLongitude;
  /// Display string for the stop location, if available.
  String? get stopLocationAddress => _stopLocationAddress;

  // Combine online + pending timesheets for display
  /// Pending offline entries followed by the loaded server entries.
  List<TimesheetModel> get allTimesheets {
    return [..._pendingTimesheets, ..._timesheets];
  }

  /// Today's timesheets loaded for the dashboard (separate from the list screen's data).
  List<TimesheetModel> get dashboardTimesheets => _dashboardTimesheets;
  /// Whether the dashboard timesheet fetch is in progress.
  bool get isDashboardTimesheetsLoading => _isDashboardTimesheetsLoading;

  /// Clears in-memory timesheet data without touching an active timer.
  /// Called on account switch so stale records from the previous account
  /// don't bleed into the new session's UI.
  void reset() {
    _lastLoadEmpty = false;
    _timesheets = [];
    _pendingTimesheets = [];
    _errorMessage = null;
    _currentPage = 0;
    _totalCount = 0;
    _searchQuery = '';
    selectedFilters = {};
    selectedGroupBy = null;
    _dailySummary = {};
    _weeklySummary = {};
    _isOfflineMode = false;
    _connectivitySub?.cancel();
    _timer?.cancel();
    _timer = null;
    _stopwatch = null;
    _currentDuration = Duration.zero;
    _accumulatedDuration = Duration.zero;
    _isPaused = false;
    _activeProjectId = null;
    _activeTaskId = null;
    _activeProjectName = null;
    _activeTaskName = null;
    _timerStartTime = null;
    _startLatitude = null;
    _startLongitude = null;
    _startLocationAddress = null;
    _stopLatitude = null;
    _stopLongitude = null;
    _stopLocationAddress = null;
    // Invalidate the probed field-support flag — a different Odoo instance
    // after account switch may have a different schema, so we optimistically
    // try `status` again on the first RPC call.
    resetStatusFieldSupport();
    notifyListeners();
  }

  /// Clears loaded data and refetches from the server; used when the app comes back to the foreground.
  void refreshOnResume() {
    _timesheets = [];
    _pendingTimesheets = [];
    _isLoading = true;
    _isOfflineMode = false;
    _errorMessage = null;
    notifyListeners();
    fetchTimesheets(forceRefresh: true);
  }

  /// Today's total hours
  double get todayHours {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    return _dailySummary[today] ?? 0.0;
  }

  /// This week's total hours
  double get weeklyHours {
    final now = DateTime.now();
    final weekStart = now.subtract(Duration(days: now.weekday - 1));

    double total = 0;
    // Sum up days in the current week from _dailySummary
    for (int i = 0; i < 7; i++) {
      final day = weekStart.add(Duration(days: i));
      final dayKey = DateFormat('yyyy-MM-dd').format(day);
      total += _dailySummary[dayKey] ?? 0.0;
    }
    
    if (isTimerRunning) {
      total += _currentDuration.inSeconds / 3600.0;
    }
    return total;
  }

  /// Monthly total hours
  double get monthlyHours {
    final now = DateTime.now();
    double total = 0;
    _dailySummary.forEach((date, hours) {
      if (date.startsWith('${now.year}-${now.month.toString().padLeft(2, '0')}')) {
        total += hours;
      }
    });

    if (isTimerRunning) {
      total += _currentDuration.inSeconds / 3600.0;
    }
    return total;
  }

  /// Enables or disables GPS recording for the timer.
  void toggleGps(bool enabled) {
    _gpsEnabled = enabled;
    notifyListeners();
  }

  /// Odoo 18-style "Favorite" project/task logic
  /// Analyzes the last [limit] entries to find the most frequent (mode) project and task.
  Map<String, dynamic>? getFavoriteProjectAndTask({int limit = 10}) {
    if (allTimesheets.isEmpty) return null;

    final recent = allTimesheets.take(limit).toList();
    if (recent.isEmpty) return null;

    // Count projects
    final projectCounts = <int, int>{};
    final projectNames = <int, String>{};
    for (final ts in recent) {
      if (ts.projectId != null) {
        projectCounts[ts.projectId!] = (projectCounts[ts.projectId!] ?? 0) + 1;
        if (ts.projectName != null) projectNames[ts.projectId!] = ts.projectName!;
      }
    }

    if (projectCounts.isEmpty) return null;

    // Find mode project (most frequent)
    int? favoriteProjectId;
    int maxCount = -1;
    for (final entry in projectCounts.entries) {
      if (entry.value > maxCount) {
        maxCount = entry.value;
        favoriteProjectId = entry.key;
      }
    }

    if (favoriteProjectId == null) return null;

    // Count tasks within the favorite project among these recent entries
    final taskCounts = <int, int>{};
    final taskNames = <int, String>{};
    for (final ts in recent) {
      if (ts.projectId == favoriteProjectId && ts.taskId != null) {
        taskCounts[ts.taskId!] = (taskCounts[ts.taskId!] ?? 0) + 1;
        if (ts.taskName != null) taskNames[ts.taskId!] = ts.taskName!;
      }
    }

    int? favoriteTaskId;
    int maxTaskCount = -1;
    for (final entry in taskCounts.entries) {
      if (entry.value > maxTaskCount) {
        maxTaskCount = entry.value;
        favoriteTaskId = entry.key;
      }
    }

    return {
      'projectId': favoriteProjectId,
      'projectName': projectNames[favoriteProjectId],
      'taskId': favoriteTaskId,
      'taskName': favoriteTaskId != null ? taskNames[favoriteTaskId] : null,
    };
  }

  /// Initialize - restore timer state and load pending timesheets.
  Future<void> initialize() async {
    await _loadPendingTimesheets();
    await _restoreTimerState();
    _computeSummaries();
  }

  static const String _cacheKeyTimesheets = 'timesheets_list';

  Future<void> _saveTimesheetsToCache() async {
    try {
      final list = _timesheets.map((t) => t.toJson()).toList();
      HiveService.timesheets.put(_cacheKeyTimesheets, jsonEncode(list));
    } catch (_) {
      // Intentionally ignored.
    }
  }

  Future<bool> _loadTimesheetsFromCache() async {
    try {
      final json = HiveService.timesheets.get(_cacheKeyTimesheets);
      if (json == null) return false;
      final list = jsonDecode(json) as List<dynamic>;
      _timesheets = list
          .map((e) => TimesheetModel.fromLocalJson(e as Map<String, dynamic>))
          .toList();
      _totalCount = _timesheets.length;
      return _timesheets.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  /// Loads a page of timesheets from Odoo (or the local cache when offline), syncing pending
  /// entries first when online.
  ///
  /// [search], [filters] and [groupBy] update the stored query when provided; [page] selects
  /// the zero-based page; [forceRefresh] bypasses the in-progress guard and resets to page 0
  /// unless [page] is given; [showShimmer] shows the skeleton even over cached data.
  Future<void> fetchTimesheets({
    bool forceRefresh = false,
    bool showShimmer = false,
    String? search,
    Map<String, dynamic>? filters,
    String? groupBy,
    int? page,
  }) async {
    if (_isLoading && !forceRefresh) return;

    // Claimed only once this call has committed to actually running (past
    // the guard above), so a merely-redundant call that bails out there
    // can't invalidate a real, still-in-flight request's token.
    final int myToken = ++_fetchToken;

    if (search != null) _searchQuery = search;
    if (filters != null) selectedFilters = filters;
    if (groupBy != null) selectedGroupBy = groupBy;

    // An explicit page wins over forceRefresh's reset-to-0 — nextPage()/
    // previousPage() pass both (forceRefresh to bypass the `_isLoading`
    // guard above, page to actually move), and that must land on the
    // requested page rather than snapping back to 0.
    if (page != null) {
      _currentPage = page;
    } else if (forceRefresh) {
      _currentPage = 0;
      // Keep old timesheets to avoid layout jitter, but mark as loading
      // _timesheets = [];
    }

    // User-initiated refresh: surface the shimmer even over cached data.
    if (showShimmer) _isRefreshing = true;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Check connectivity
      final hasInternet =
      await ConnectivityService.instance.hasInternetAccess();
      if (myToken != _fetchToken) return;
      _isOfflineMode = !hasInternet;

      if (!hasInternet) {
        final loaded = await _loadTimesheetsFromCache();
        if (myToken != _fetchToken) return;
        if (!loaded && _timesheets.isEmpty) {
          _errorMessage = 'No cached data available. Connect to the internet and try again.';
        }
        _isLoading = false;
        notifyListeners();
        return;
      }

      // Try to sync pending timesheets first
      if (_pendingTimesheets.isNotEmpty) {
        final synced =
        await OfflineTimesheetService.instance.syncPendingTimesheets();
        if (synced > 0) {
          await _loadPendingTimesheets();
        }
      }

      final session = await OdooSessionManager.getCurrentSession();
      if (session == null || session.userId == null) {
        _isLoading = false;
        notifyListeners();
        return;
      }
      

      final versionUtil = OdooVersionUtil(session.odooSession.serverVersion);
      // Block on the probe so the first read reflects the probed answer.
      // buildFields() reads the live cached flag so the retry path below
      // picks up the flip without needing to re-await.
      await isStatusFieldSupported();
      List<String> buildFields() {
        return [
          'id',
          'name',
          'project_id',
          'task_id',
          'user_id',
          'date',
          'unit_amount',
          if (_statusFieldSupported == true) 'status',
          if (!versionUtil.isLegacy) 'readonly_timesheet',
        ];
      }

      final List<dynamic> domain = [
        ['user_id', '=', session.userId],
        ['project_id', '!=', false],
      ];

      if (_searchQuery.isNotEmpty) {
        domain.add('|');
        domain.add(['project_id.name', 'ilike', _searchQuery]);
        domain.add('|');
        domain.add(['task_id.name', 'ilike', _searchQuery]);
        domain.add(['name', 'ilike', _searchQuery]);
      }

      // Apply date-range filters (OR when multiple are active)
      final dateClauses = <List<List<dynamic>>>[];
      final now = DateTime.now();
      final todayStart = DateTime(now.year, now.month, now.day);
      String fmt(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

      if (selectedFilters['filter_today'] == true) {
        dateClauses.add([
          ['date', '>=', fmt(todayStart)],
          ['date', '<', fmt(todayStart.add(const Duration(days: 1)))],
        ]);
      }
      if (selectedFilters['filter_yesterday'] == true) {
        final yStart = todayStart.subtract(const Duration(days: 1));
        dateClauses.add([
          ['date', '>=', fmt(yStart)],
          ['date', '<', fmt(todayStart)],
        ]);
      }
      if (selectedFilters['filter_this_week'] == true) {
        final weekStart =
            todayStart.subtract(Duration(days: todayStart.weekday - 1));
        dateClauses.add([
          ['date', '>=', fmt(weekStart)],
          ['date', '<', fmt(weekStart.add(const Duration(days: 7)))],
        ]);
      }
      if (selectedFilters['filter_this_month'] == true) {
        final monthStart = DateTime(now.year, now.month, 1);
        final monthEnd = DateTime(now.year, now.month + 1, 1);
        dateClauses.add([
          ['date', '>=', fmt(monthStart)],
          ['date', '<', fmt(monthEnd)],
        ]);
      }

      if (dateClauses.length == 1) {
        domain.addAll(dateClauses.first);
      } else if (dateClauses.length > 1) {
        for (var i = 0; i < dateClauses.length - 1; i++) {
          domain.add('|');
        }
        for (final sub in dateClauses) {
          domain.add('&');
          domain.addAll(sub);
        }
      }


      Future<dynamic> runSearchRead() {
        return OdooSessionManager.safeCallKw({
          'model': 'account.analytic.line',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': domain,
            'fields': buildFields(),
            'order': 'date DESC, id DESC',
            'limit': _itemsPerPage,
            'offset': _currentPage * _itemsPerPage,
          },
        });
      }

      dynamic result;
      try {
        result = await runSearchRead();
      } catch (e) {
        // Self-healing safety net: if the probe said `status` was present
        // but the read still rejects it, flip the cached answer and retry.
        if (_statusFieldSupported == true && _isInvalidStatusFieldError(e)) {
          _statusFieldSupported = false;
          result = await runSearchRead();
        } else {
          rethrow;
        }
      }

      final count = await OdooSessionManager.safeCallKw({
        'model': 'account.analytic.line',
        'method': 'search_count',
        'args': [domain],
        'kwargs': {},
      });

      // Discard results from a call superseded by a newer fetchTimesheets()
      // (e.g. a rapid double-tap on Next) — whichever response arrives last
      // must not be allowed to silently overwrite a more recent request's
      // state with stale data.
      if (myToken != _fetchToken) return;

      _totalCount = count ?? 0;

      if (result is List) {
        _timesheets =
            result.map((json) => TimesheetModel.fromOdoo(json)).toList();
        // Save to Hive for offline access.
        await _saveTimesheetsToCache();
      }

      await _fetchSummaries(session.userId);

      _isOfflineMode = false;
    } catch (e) {
      _errorMessage = mapError(e).subtitle;
      final hasInternet =
      await ConnectivityService.instance.hasInternetAccess();

      _isOfflineMode = !hasInternet;
    } finally {
      // A superseded call reaching here must not touch the loading flags —
      // the newer call that superseded it owns them and will clear them
      // itself.
      if (myToken == _fetchToken) {
        if (_errorMessage == null &&
            _searchQuery.isEmpty &&
            selectedFilters.isEmpty) {
          _lastLoadEmpty = allTimesheets.isEmpty;
        }
        _isLoading = false;
        _isRefreshing = false;
        notifyListeners();
      }
    }
  }

  /// Fetches today's timesheet entries for the Dashboard only.
  /// Writes to [_dashboardTimesheets] / [_isDashboardTimesheetsLoading] and
  /// never touches [_timesheets] or [_isLoading], so Dashboard fetches cannot
  /// contaminate the TimesheetListScreen state. Also populates [_dailySummary]
  /// so [todayHours] / [weeklyHours] stats on the dashboard are accurate.
  Future<void> fetchDashboardTimesheets({bool forceRefresh = false}) async {
    if (_isDashboardTimesheetsLoading && !forceRefresh) return;

    // Stale-while-revalidate: only show shimmer on first load (no data yet).
    // If cached data exists, refresh silently so the UI doesn't flicker.
    final bool silent = _dashboardTimesheets.isNotEmpty;
    if (!silent) {
      _isDashboardTimesheetsLoading = true;
      notifyListeners();
    }

    try {
      final hasInternet = await ConnectivityService.instance.hasInternetAccess();
      if (!hasInternet) return;

      final session = await OdooSessionManager.getCurrentSession();
      if (session == null) return;

      await isStatusFieldSupported();
      List<String> buildFields() => [
        'id', 'name', 'project_id', 'task_id', 'user_id', 'date', 'unit_amount',
        if (_statusFieldSupported == true) 'status',
      ];

      final now = DateTime.now();
      final today = DateFormat('yyyy-MM-dd').format(now);
      final tomorrow = DateFormat('yyyy-MM-dd').format(now.add(const Duration(days: 1)));

      final domain = [
        ['user_id', '=', session.userId],
        ['project_id', '!=', false],
        ['date', '>=', today],
        ['date', '<', tomorrow],
      ];

      Future<dynamic> runRead() => OdooSessionManager.safeCallKw({
        'model': 'account.analytic.line',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': domain,
          'fields': buildFields(),
          'order': 'date DESC, id DESC',
          'limit': 20,
          'offset': 0,
        },
      });

      dynamic result;
      try {
        result = await runRead();
      } catch (e) {
        if (_statusFieldSupported == true && _isInvalidStatusFieldError(e)) {
          _statusFieldSupported = false;
          result = await runRead();
        } else {
          rethrow;
        }
      }

      if (result is List) {
        _dashboardTimesheets = result.map((json) => TimesheetModel.fromOdoo(json)).toList();
      }

      await _fetchSummaries(session.userId);
    } catch (_) {
      // Intentionally ignored.
    } finally {
      _isDashboardTimesheetsLoading = false;
      notifyListeners();
    }
  }

  /// NEXT PAGE
  void nextPage() {
    if ((_currentPage + 1) * _itemsPerPage >= _totalCount) return;

    _currentPage++;
    // forceRefresh so this can't be silently dropped by the `_isLoading`
    // guard in fetchTimesheets — without it, a double-tap on Next while the
    // first page change is still loading would mutate _currentPage twice
    // but the second fetchTimesheets() call would bail out immediately.
    fetchTimesheets(forceRefresh: true, page: _currentPage);
  }

  /// PREVIOUS PAGE
  void previousPage() {
    if (_currentPage == 0) return;

    _currentPage--;
    fetchTimesheets(forceRefresh: true, page: _currentPage);
  }

  /// Start timer with optional GPS recording.
  Future<void> startTimer({
    required int projectId,
    int? taskId,
    String? projectName,
    String? taskName,
  }) async {
    if (projectId <= 0) {
      return;
    }

    // Callers must end any active timer first (via showTimerSwitchSaveDialog).
    // Guard covers both running AND paused — a paused session must be saved or
    // discarded before a new one can start.
    if (_stopwatch != null) {
      return;
    }

    _stopwatch = Stopwatch()..start();
    _accumulatedDuration = Duration.zero;
    _isPaused = false;
    _activeProjectId = projectId;
    _activeTaskId = taskId;
    _activeProjectName = projectName;
    _activeTaskName = taskName;
    final startedAt = DateTime.now();
    _timerStartTime = startedAt;

    // Reset GPS fields
    _startLatitude = null;
    _startLongitude = null;
    _startLocationAddress = null;
    _stopLatitude = null;
    _stopLongitude = null;
    _stopLocationAddress = null;

    // Start the periodic tick immediately so the UI responds without delay.
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_stopwatch != null) {
        _currentDuration = currentDuration;
        notifyListeners();
      } else {
        timer.cancel();
      }
    });
    notifyListeners();

    // GPS fetch and persistence happen in the background — they must not block
    // the timer start so the user sees the counter move instantly.
    Future(() async {
      // The timer may be discarded/saved (or replaced) while GPS is being
      // fetched; only touch state that still belongs to *this* session.
      bool stillActive() => _timerStartTime == startedAt;

      if (_gpsEnabled) {
        final location = await GpsTrackingService.instance.getCurrentLocation();
        if (!stillActive()) return;
        if (location != null) {
          _startLatitude = location.latitude;
          _startLongitude = location.longitude;
          _startLocationAddress = location.address;
        }
      }
      if (!stillActive()) return;
      await OfflineTimesheetService.instance.saveTimerState(
        projectId: projectId,
        taskId: taskId,
        projectName: projectName,
        taskName: taskName,
        startTime: startedAt,
        latitude: _startLatitude,
        longitude: _startLongitude,
        locationAddress: _startLocationAddress,
        isPaused: _isPaused,
        accumulatedSeconds: _accumulatedDuration.inSeconds,
        lastResumeTime: startedAt,
      );
    });
  }

  /// Pause the running timer.
  Future<void> pauseTimer() async {
    if (_stopwatch == null || !_stopwatch!.isRunning) return;

    _stopwatch!.stop();
    _timer?.cancel();
    _isPaused = true;
    _currentDuration = currentDuration;

    // Save state with isPaused = true
    await OfflineTimesheetService.instance.saveTimerState(
      projectId: _activeProjectId!,
      taskId: _activeTaskId,
      projectName: _activeProjectName,
      taskName: _activeTaskName,
      startTime: _timerStartTime!,
      latitude: _startLatitude,
      longitude: _startLongitude,
      locationAddress: _startLocationAddress,
      isPaused: true,
      accumulatedSeconds: currentDuration.inSeconds,
    );

    notifyListeners();
  }

  /// Resume a paused timer.
  Future<void> resumeTimer() async {
    if (_stopwatch == null || _stopwatch!.isRunning) return;

    // Fold the frozen Stopwatch elapsed (= time before the pause) into
    // _accumulatedDuration, then start a fresh Stopwatch from 0.
    // This keeps currentDuration correct AND makes persistence simple:
    //   accumulatedSeconds = full history up to this moment
    //   lastResumeTime     = the wall-clock zero for the new running segment
    // On kill+restart: total = accumulatedSeconds + (now - lastResumeTime)
    _accumulatedDuration = currentDuration;
    _stopwatch = Stopwatch()..start();
    _isPaused = false;

    // Restart periodic timer
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_stopwatch != null) {
        _currentDuration = currentDuration;
        notifyListeners();
      } else {
        timer.cancel();
      }
    });

    final resumeTime = DateTime.now();
    await OfflineTimesheetService.instance.saveTimerState(
      projectId: _activeProjectId!,
      taskId: _activeTaskId,
      projectName: _activeProjectName,
      taskName: _activeTaskName,
      startTime: _timerStartTime!,
      latitude: _startLatitude,
      longitude: _startLongitude,
      locationAddress: _startLocationAddress,
      isPaused: false,
      accumulatedSeconds: _accumulatedDuration.inSeconds,
      lastResumeTime: resumeTime,
    );

    notifyListeners();
  }

  /// Stop timer and optionally capture GPS location.
  Future<void> stopTimer() async {
    _stopwatch?.stop();
    _timer?.cancel();
    notifyListeners(); // Immediate UI feedback (e.g., stop animations)

    // Capture GPS on stop
    if (_gpsEnabled) {
      try {
        final location = await GpsTrackingService.instance.getCurrentLocation();
        if (location != null) {
          _stopLatitude = location.latitude;
          _stopLongitude = location.longitude;
          _stopLocationAddress = location.address;
        }
      } catch (_) {
        // Intentionally ignored.
      }
    }

    notifyListeners();
  }

  /// Reset the timer without saving.
  void discardTimer() {
    _stopwatch?.stop();
    _stopwatch = null;
    _timer?.cancel();
    _currentDuration = Duration.zero;
    _accumulatedDuration = Duration.zero;
    _isPaused = false;
    _activeProjectId = null;
    _activeTaskId = null;
    _activeProjectName = null;
    _activeTaskName = null;
    _timerStartTime = null;
    _startLatitude = null;
    _startLongitude = null;
    _startLocationAddress = null;
    _stopLatitude = null;
    _stopLongitude = null;
    _stopLocationAddress = null;
    OfflineTimesheetService.instance.clearTimerState();
    notifyListeners();
  }

  /// Save timer as timesheet (uses offline mode if no internet).
  bool _isSavingTimer = false;

  /// Saves the active timer as a timesheet line for its project/task, or queues it offline.
  ///
  /// [status] is the Odoo status value; [roundUpToMinute] logs a timer shorter than one minute
  /// as exactly one minute. Returns true when the entry was saved or queued.
  Future<bool> saveTimerAsTimesheet(
    String description, {
    String status = 'ongoing',
    // Log a timer shorter than 1 minute as exactly 1 minute.
    bool roundUpToMinute = false,
  }) async {
    if (_isSavingTimer) return false;
    _isSavingTimer = true;
    try {
      return await _saveTimerAsTimesheetImpl(
        description,
        status: status,
        roundUpToMinute: roundUpToMinute,
      );
    } finally {
      _isSavingTimer = false;
    }
  }

  Future<bool> _saveTimerAsTimesheetImpl(
    String description, {
    String status = 'ongoing',
    bool roundUpToMinute = false,
  }) async {
    if (_stopwatch == null || _activeProjectId == null) return false;

    var seconds = _stopwatch!.elapsed.inSeconds;
    if (roundUpToMinute && seconds < 60) seconds = 60;
    final hours = seconds / 3600.0;
    final now = DateTime.now();

    final session = await OdooSessionManager.getCurrentSession();
    final bool statusSupported = await isStatusFieldSupported();
    final values = <String, dynamic>{
      'name': description,
      'project_id': _activeProjectId,
      'unit_amount': hours,
      'date': DateFormat('yyyy-MM-dd').format(now),
      if (statusSupported) 'status': status,
    };
    if (_activeTaskId != null) values['task_id'] = _activeTaskId;
    
    // Add company_id to avoid multi-company validation issues in Odoo 18
    if (session != null && session.companyId > 0) {
      values['company_id'] = session.companyId;
    }

    final success = await _createOrQueue(
      values,
      () => TimesheetModel(
        id: 0,
        name: values['name'],
        projectId: _activeProjectId,
        projectName: _activeProjectName,
        taskId: _activeTaskId,
        taskName: _activeTaskName,
        date: now,
        unitAmount: hours,
        latitude: _startLatitude,
        longitude: _startLongitude,
        locationAddress: _startLocationAddress,
        isSynced: false,
        localId: '${now.millisecondsSinceEpoch}',
        status: status,
      ),
    );
    final hasInternet = _lastSaveResult?.status == TimesheetSaveStatus.saved;

    if (success) {
      _stopwatch = null;
      _currentDuration = Duration.zero;
      _accumulatedDuration = Duration.zero;
      _isPaused = false;
      _activeProjectId = null;
      _activeTaskId = null;
      _activeProjectName = null;
      _activeTaskName = null;
      _timerStartTime = null;
      _startLatitude = null;
      _startLongitude = null;
      _startLocationAddress = null;
      _stopLatitude = null;
      _stopLongitude = null;
      _stopLocationAddress = null;
      await OfflineTimesheetService.instance.clearTimerState();

      if (hasInternet) {
        fetchTimesheets(forceRefresh: true);
      }
    }
    return success;
  }

  /// Save the active timer as a single timesheet entry, overriding the
  /// project/task/description with the caller-supplied values.
  Future<bool> saveTimerAsTimesheetWithOverride({
    required int projectIdOverride,
    int? taskIdOverride,
    String? projectNameOverride,
    String? taskNameOverride,
    required String descriptionOverride,
    String status = 'ongoing',
    // Log a timer shorter than 1 minute as exactly 1 minute (the minimum
    // entry) instead of the few seconds it actually ran.
    bool roundUpToMinute = false,
  }) async {
    if (_stopwatch == null) return false;
    var seconds = currentDuration.inSeconds;
    if (roundUpToMinute && seconds < 60) seconds = 60;
    final hours = seconds / 3600.0;
    final now = DateTime.now();
    final session = await OdooSessionManager.getCurrentSession();
    final bool statusSupported = await isStatusFieldSupported();
    final values = <String, dynamic>{
      'name': descriptionOverride,
      'project_id': projectIdOverride,
      'unit_amount': hours,
      'date': DateFormat('yyyy-MM-dd').format(now),
      if (statusSupported) 'status': status,
    };
    if (taskIdOverride != null) values['task_id'] = taskIdOverride;
    if (session != null && session.companyId > 0) {
      values['company_id'] = session.companyId;
    }

    final success = await _createOrQueue(
      values,
      () => TimesheetModel(
        id: 0,
        name: descriptionOverride,
        projectId: projectIdOverride,
        projectName: projectNameOverride,
        taskId: taskIdOverride,
        taskName: taskNameOverride,
        date: now,
        unitAmount: hours,
        latitude: _startLatitude,
        longitude: _startLongitude,
        locationAddress: _startLocationAddress,
        isSynced: false,
        localId: '${now.millisecondsSinceEpoch}',
        status: status,
      ),
    );
    final hasInternet = _lastSaveResult?.status == TimesheetSaveStatus.saved;

    if (success) {
      _stopwatch = null;
      _currentDuration = Duration.zero;
      _accumulatedDuration = Duration.zero;
      _isPaused = false;
      _activeProjectId = null;
      _activeTaskId = null;
      _activeProjectName = null;
      _activeTaskName = null;
      _timerStartTime = null;
      _startLatitude = null;
      _startLongitude = null;
      _startLocationAddress = null;
      _stopLatitude = null;
      _stopLongitude = null;
      _stopLocationAddress = null;
      await OfflineTimesheetService.instance.clearTimerState();
      if (hasInternet) fetchTimesheets(forceRefresh: true);
    }
    return success;
  }

  /// Split the active timer across two tasks and save both entries.
  Future<bool> saveTimerAsSplit({
    required int project1Id,
    int? task1Id,
    String? project1Name,
    String? task1Name,
    required String description1,
    required double hours1,
    required int project2Id,
    int? task2Id,
    String? project2Name,
    String? task2Name,
    required String description2,
    required double hours2,
    String status = 'ongoing',
  }) async {
    final now = DateTime.now();
    final ok1 = await quickLog(
      projectId: project1Id,
      taskId: task1Id,
      hours: hours1,
      description: description1,
      projectName: project1Name,
      taskName: task1Name,
      date: now,
      status: status,
    );
    if (!ok1) return false; // quickLog already recorded the failure message
    final firstResult = _lastSaveResult;
    final ok2 = await quickLog(
      projectId: project2Id,
      taskId: task2Id,
      hours: hours2,
      description: description2,
      projectName: project2Name,
      taskName: task2Name,
      date: now,
      status: status,
    );
    if (ok2) {
      discardTimer();
      // One snackbar for the pair: queued if either part is queued.
      if (firstResult?.status == TimesheetSaveStatus.queuedOffline) _setQueued();
    } else {
      _setFailed(
        'Entry 1 was saved, but entry 2 failed: '
        '${_lastSaveResult?.message ?? 'unknown error'}',
      );
    }
    return ok2;
  }

  /// Quick log: create a timesheet directly (online or offline).
  Future<bool> quickLog({
    required int projectId,
    int? taskId,
    required double hours,
    required String description,
    String? projectName,
    String? taskName,
    DateTime? date,
    String status = 'ongoing',
  }) async {
    final logDate = date ?? DateTime.now();
    final session = await OdooSessionManager.getCurrentSession();
    final bool statusSupported = await isStatusFieldSupported();
    final values = <String, dynamic>{
      'name': description,
      'project_id': projectId,
      'unit_amount': hours,
      'date': DateFormat('yyyy-MM-dd').format(logDate),
      if (statusSupported) 'status': status,
    };
    if (taskId != null) values['task_id'] = taskId;

    // Add company_id to avoid multi-company validation issues in Odoo 18
    if (session != null && session.companyId > 0) {
      values['company_id'] = session.companyId;
    }

    // Capture GPS for quick log
    double? lat, lng;
    String? addr;
    if (_gpsEnabled) {
      final location = await GpsTrackingService.instance.getCurrentLocation();
      if (location != null) {
        lat = location.latitude;
        lng = location.longitude;
        addr = location.address;
      }
    }

    final saved = await _createOrQueue(
      values,
      () => TimesheetModel(
        id: 0,
        name: values['name'],
        projectId: projectId,
        projectName: projectName,
        taskId: taskId,
        taskName: taskName,
        date: logDate,
        unitAmount: hours,
        latitude: lat,
        longitude: lng,
        locationAddress: addr,
        isSynced: false,
        localId: '${DateTime.now().millisecondsSinceEpoch}',
        status: status,
      ),
    );
    if (saved && _lastSaveResult?.status == TimesheetSaveStatus.saved) {
      fetchTimesheets(forceRefresh: true);
    }
    return saved;
  }

  // ── Save outcome (drives the success / warning / error snackbars) ─────────

  TimesheetSaveResult? _lastSaveResult;

  /// Outcome of the most recent save (create, update, timer save, quick log):
  /// saved on the server, queued on the device because there is no
  /// connection, or rejected by the server (with Odoo's message).
  TimesheetSaveResult? get lastSaveResult => _lastSaveResult;

  // True when the last failed create was a connectivity problem (worth
  // queueing for later) rather than a rejection by Odoo (which would fail
  // again on every retry).
  bool _lastFailureRetryable = false;

  void _setSaved([String? message]) {
    _lastSaveResult = TimesheetSaveResult(TimesheetSaveStatus.saved, message);
  }

  void _setQueued() {
    _lastSaveResult = const TimesheetSaveResult(TimesheetSaveStatus.queuedOffline);
  }

  void _setFailed(String message) {
    _lastSaveResult = TimesheetSaveResult(TimesheetSaveStatus.failed, message);
  }

  static bool _isNetworkError(Object e) {
    final type = e.runtimeType.toString();
    if (type == 'SocketException' ||
        type == 'TimeoutException' ||
        type == 'ClientException' ||
        type == 'HandshakeException' ||
        type == 'NoInternetException' ||
        type == 'ServerUnreachableException') {
      return true;
    }
    final text = e.toString();
    return text.contains('SocketException') ||
        text.contains('Failed host lookup') ||
        text.contains('Connection refused') ||
        text.contains('Connection reset') ||
        text.contains('Connection closed');
  }

  /// Odoo's own error text (e.g. "Timesheets must be created with an active
  /// employee in the selected companies."), falling back to the generic
  /// mapped message.
  static String _serverMessage(Object e) {
    final text = e.toString();
    // The error text is the `message:` that has no braces before `arguments:`
    // (the outer "message: Odoo Server Error, data: {…" must not match).
    final m = RegExp(r'message: ([^{}]*?), arguments:', dotAll: true)
        .firstMatch(text);
    if (m != null) {
      final msg = m.group(1)!.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (msg.isNotEmpty) return msg;
    }
    return mapError(e).subtitle;
  }

  /// Creates the entry on the server. If Odoo is unreachable (no internet /
  /// timeout) the entry is queued on the device and the result is
  /// [TimesheetSaveStatus.queuedOffline]; if Odoo REJECTS it (validation,
  /// access…) nothing is queued — retrying could never succeed — and the
  /// result is [TimesheetSaveStatus.failed] with Odoo's message.
  /// Returns true when the entry is saved or queued.
  Future<bool> _createOrQueue(
    Map<String, dynamic> values,
    TimesheetModel Function() offlineEntry,
  ) async {
    final hasInternet = await ConnectivityService.instance.hasInternetAccess();
    if (hasInternet) {
      if (await createTimesheet(values)) {
        _setSaved();
        return true;
      }
      if (!_lastFailureRetryable) {
        _setFailed(_errorMessage ?? 'The server rejected this timesheet.');
        return false;
      }
    }
    await OfflineTimesheetService.instance.savePendingTimesheet(offlineEntry());
    await _loadPendingTimesheets();
    _setQueued();
    return true;
  }

  /// Creates an `account.analytic.line` from raw Odoo [values]; returns false and sets
  /// [errorMessage] on failure.
  Future<bool> createTimesheet(Map<String, dynamic> values) async {
    if (values['project_id'] == null || values['project_id'] <= 0) {
      _errorMessage = 'Invalid Project Selected';
      _lastFailureRetryable = false;
      notifyListeners();
      return false;
    }
    _lastFailureRetryable = false;
    _isLoading = true;
    notifyListeners();
    try {
      final payload = Map<String, dynamic>.from(values);
      final supported = await isStatusFieldSupported();
      if (!supported) {
        payload.remove('status');
      }
      if (payload['account_id'] == null) {
        final accountId = await resolveProjectAccountId(payload['project_id'] as int);
        if (accountId != null) payload['account_id'] = accountId;
      }
      await OdooSessionManager.safeCallKw({
        'model': 'account.analytic.line',
        'method': 'create',
        'args': [payload],
        'kwargs': {},
      });
      ReviewService().trackSignificantEvent();
      return true;
    } catch (e) {
      _lastFailureRetryable = _isNetworkError(e);
      _errorMessage = _serverMessage(e);
      notifyListeners();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Duplicates a timesheet entry to today's date
  Future<bool> duplicateTimesheet(TimesheetModel original) async {
    return await quickLog(
      projectId: original.projectId!,
      taskId: original.taskId,
      hours: original.unitAmount,
      description: original.name,
      projectName: original.projectName,
      taskName: original.taskName,
      date: DateTime.now(),
    );
  }

  /// Sync pending timesheets.
  Future<int> syncPending() async {
    final synced = await OfflineTimesheetService.instance.syncPendingTimesheets();
    if (synced > 0) {
      await _loadPendingTimesheets();
      await fetchTimesheets(forceRefresh: true);
    }
    return synced;
  }

  /// Generate daily breakdown for a date range.
  List<Map<String, dynamic>> getDailyBreakdown({int days = 7}) {
    final result = <Map<String, dynamic>>[];
    final now = DateTime.now();
    final todayStr = DateFormat('yyyy-MM-dd').format(now);

    for (int i = 0; i < days; i++) {
      final day = now.subtract(Duration(days: i));
      final dayStr = DateFormat('yyyy-MM-dd').format(day);
      final dayTimesheets = allTimesheets
          .where((ts) => DateFormat('yyyy-MM-dd').format(ts.date) == dayStr)
          .toList();
      double totalHours = dayTimesheets.fold(0.0, (s, ts) => s + ts.unitAmount);

      // Add active timer hours if this is today
      if (dayStr == todayStr && isTimerRunning) {
        totalHours += _currentDuration.inSeconds / 3600.0;
      }

      result.add({
        'date': day,
        'dayLabel': DateFormat('EEE').format(day),
        'dateLabel': DateFormat('MMM dd').format(day),
        'hours': totalHours,
        'entries': dayTimesheets.length,
        'timesheets': dayTimesheets,
      });
    }
    return result;
  }

  /// Get weekly breakdown grouped by week.
  List<Map<String, dynamic>> getWeeklyBreakdown({int weeks = 4}) {
    final result = <Map<String, dynamic>>[];
    final now = DateTime.now();

    for (int w = 0; w < weeks; w++) {
      final weekEnd = now.subtract(Duration(days: w * 7));
      final weekStart = weekEnd.subtract(Duration(days: weekEnd.weekday - 1));
      final weekEndDate = weekStart.add(const Duration(days: 6));

      final weekTimesheets = allTimesheets.where((ts) {
        return ts.date.isAfter(weekStart.subtract(const Duration(days: 1))) &&
            ts.date.isBefore(weekEndDate.add(const Duration(days: 1)));
      }).toList();

      double totalHours = weekTimesheets.fold(0.0, (s, ts) => s + ts.unitAmount);

      // Add active timer hours if this is the current week
      if (w == 0 && isTimerRunning) {
        totalHours += _currentDuration.inSeconds / 3600.0;
      }

      result.add({
        'weekStart': weekStart,
        'weekEnd': weekEndDate,
        'label': 'Week of ${DateFormat('MMM dd').format(weekStart)}',
        'hours': totalHours,
        'entries': weekTimesheets.length,
      });
    }
    return result;
  }

  void _computeSummaries() {
    // This is now mostly for offline/pending data
    // The main summaries come from _fetchSummaries
    for (final ts in _pendingTimesheets) {
      final dayKey = DateFormat('yyyy-MM-dd').format(ts.date);
      _dailySummary[dayKey] = (_dailySummary[dayKey] ?? 0) + ts.unitAmount;
    }
    notifyListeners();
  }

  Future<void> _fetchSummaries(int userId) async {
    try {
      final now = DateTime.now();
      final monthStart = DateTime(now.year, now.month, 1);
      final monthStartStr = DateFormat('yyyy-MM-dd').format(monthStart);

      final summaryDomain = [
        ['user_id', '=', userId],
        ['date', '>=', monthStartStr],
      ];
      dynamic result;
      try {
        // Odoo 19+: read_group() no longer accepts `fields`; use
        // formatted_read_group() which returns one dict per group.
        result = await OdooSessionManager.safeCallKw({
          'model': 'account.analytic.line',
          'method': 'formatted_read_group',
          'args': [summaryDomain],
          'kwargs': {
            'groupby': ['date:day'],
            'aggregates': ['unit_amount:sum'],
          },
        });
      } catch (_) {
        // Odoo <= 18 has no formatted_read_group.
        result = await OdooSessionManager.safeCallKw({
          'model': 'account.analytic.line',
          'method': 'read_group',
          'args': [],
          'kwargs': {
            'domain': summaryDomain,
            'fields': ['unit_amount', 'date'],
            'groupby': ['date:day'],
          },
        });
      }


      if (result is List) {
        _dailySummary = {};
        for (var group in result) {
          // formatted_read_group (Odoo 19+): ['yyyy-MM-dd', label];
          // legacy read_group: a display string like "01 Apr 2026".
          final rawDay = group['date:day'];
          final dateStr = rawDay is List && rawDay.isNotEmpty
              ? rawDay.first?.toString()
              : rawDay?.toString();
          if (dateStr != null) {
            // Odoo returns dates like "01 Apr 2026" from read_group.
            // Normalize to yyyy-MM-dd for consistent lookups.
            String normalizedKey;
            final range = group['__range']?['date:day'];
            if (rawDay is List) {
              normalizedKey = dateStr.substring(0, 10);
            } else if (range != null && range['from'] != null) {
              normalizedKey = range['from'].toString().substring(0, 10);
            } else {
              // Fallback: try parsing the display string
              try {
                final parsed = DateFormat('dd MMM yyyy').parse(dateStr);
                normalizedKey = DateFormat('yyyy-MM-dd').format(parsed);
              } catch (_) {
                normalizedKey = dateStr;
              }
            }
            _dailySummary[normalizedKey] =
                ((group['unit_amount:sum'] ?? group['unit_amount']) ?? 0.0)
                    .toDouble();
          }
        }
        _computeSummaries();
      }
    } catch (_) {
      // Intentionally ignored.
    }
  }

  /// Writes [values] to the timesheet with the given [id], then refreshes the list.
  Future<bool> updateTimesheet(int id, Map<String, dynamic> values) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Normalize null values to false for Odoo
      final normalized = Map<String, dynamic>.from(values);
      if (normalized['task_id'] == null) {
        normalized['task_id'] = false;
      }
      // Drop 'status' only when the probe confirms this server doesn't
      // expose it — on servers that DO support it, keep the user's value.
      final statusSupported = await isStatusFieldSupported();
      if (!statusSupported) {
        normalized.remove('status');
      }

      await OdooSessionManager.safeCallKw({
        'model': 'account.analytic.line',
        'method': 'write',
        'args': [
          [id],
          normalized,
        ],
        'kwargs': {},
      });

      // Refresh timesheets to show updated data
      _isLoading = false;
      _setSaved();
      notifyListeners();
      await fetchTimesheets(forceRefresh: true);
      return true;
    } catch (e) {
      _errorMessage = _serverMessage(e);
      _setFailed(_isNetworkError(e)
          ? 'Could not reach the server. Check your connection and try again.'
          : _errorMessage!);
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Deletes [timesheet] from Odoo (when it has a server id) and from the pending queue, then refreshes the list.
  Future<bool> deleteTimesheet(TimesheetModel timesheet) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      if (timesheet.id != null && timesheet.id > 0) {
        await OdooSessionManager.safeCallKw({
          'model': 'account.analytic.line',
          'method': 'unlink',
          'args': [
            [timesheet.id]
          ],
          'kwargs': {},
        });
      }

      if (timesheet.localId != null) {
        await OfflineTimesheetService.instance.removePending(timesheet.localId!);
      }

      _isLoading = false;
      notifyListeners();
      await fetchTimesheets(forceRefresh: true);
      return true;
    } catch (e) {
      _errorMessage = mapError(e).subtitle;
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> _loadPendingTimesheets() async {
    _pendingTimesheets = await OfflineTimesheetService.instance.getPendingTimesheets();
    notifyListeners();
  }

  Future<void> _restoreTimerState() async {
    final state = await OfflineTimesheetService.instance.loadTimerState();
    if (state == null) return;

    try {
      final startTime = DateTime.parse(state['start_time']);
      _isPaused = state['is_paused'] ?? false;
      final accSeconds = state['accumulated_seconds'] ?? 0;

      _activeProjectId = state['project_id'];
      _activeTaskId = state['task_id'];
      _activeProjectName = state['project_name'];
      _activeTaskName = state['task_name'];
      _timerStartTime = startTime;
      _startLatitude = state['latitude']?.toDouble();
      _startLongitude = state['longitude']?.toDouble();
      _startLocationAddress = state['location_address'];

      // When the timer was running (not paused), add the wall-clock time that
      // passed while the app was killed or in the background so the timer
      // continues seamlessly on every restore.
      // Formula: total = accumulatedSeconds + (now − lastResumeTime)
      // lastResumeTime is saved by startTimer/resumeTimer so it always marks
      // the exact moment the running segment began.
      int totalSeconds = accSeconds;
      if (!_isPaused && state['last_resume_time'] != null) {
        try {
          final lastResume =
              DateTime.parse(state['last_resume_time'] as String);
          final deadSeconds =
              DateTime.now().difference(lastResume).inSeconds;
          if (deadSeconds > 0) totalSeconds += deadSeconds;
        } catch (_) {}
      }
      _accumulatedDuration = Duration(seconds: totalSeconds);

      // Fresh Stopwatch starts at 0; currentDuration = accumulated + 0 = correct.
      _stopwatch = Stopwatch();
      _currentDuration = currentDuration;

      if (!_isPaused) {
        _stopwatch!.start();
        _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (_stopwatch != null) {
            _currentDuration = currentDuration;
            notifyListeners();
          } else {
            timer.cancel();
          }
        });
      }

      notifyListeners();
    } catch (e) {
      await OfflineTimesheetService.instance.clearTimerState();
    }
  }
}

/// How a timesheet save ended — decides which snackbar the user sees.
enum TimesheetSaveStatus {
  /// Stored in Odoo.
  saved,

  /// Odoo could not be reached; stored on the device and synced later.
  queuedOffline,

  /// Odoo rejected it (validation, access…); nothing was stored.
  failed,
}

/// Outcome of the most recent timesheet save: its [status] and, on failure, Odoo's error message.
class TimesheetSaveResult {
  /// Which way the save ended.
  final TimesheetSaveStatus status;

  /// Odoo's error text for [TimesheetSaveStatus.failed].
  final String? message;

  /// Creates a result with [status] and an optional [message].
  const TimesheetSaveResult(this.status, [this.message]);
}
