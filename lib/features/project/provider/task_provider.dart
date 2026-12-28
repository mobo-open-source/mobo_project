import 'dart:async';
import 'dart:convert';
import 'package:mobo_project/core/services/hive_service.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/odoo_session_manager.dart';
import '../../../core/utils/odoo_binary_util.dart';
import '../../../core/utils/odoo_version_util.dart';
import '../model/task_model.dart';
import 'package:mobo_project/core/services/review_service.dart';
import '../../../core/models/app_error.dart';
import '../widgets/exctract_error.dart';

/// State holder for tasks: loads `project.task` records for the task list, kanban,
/// dashboard and project views (paged, searchable, filterable, groupable),
/// caches them in Hive for offline use, and provides task, stage, follower,
/// message and attachment operations.
class TaskProvider with ChangeNotifier {
  List<TaskModel> _tasks = [];
  bool _isLoading = false;
  String? _errorMessage;
  int? _currentProjectId;

  /// Tasks of the current page, as loaded by the last fetch.
  List<TaskModel> get tasks => _tasks;

  /// Whether a task fetch is currently in flight.
  bool get isLoading => _isLoading;

  /// Plain-text message of the last failed operation, if any.
  String? get errorMessage => _errorMessage;

  int _currentPage = 0;
  int _itemsPerPage = 40;
  int _totalCount = 0;

  String _searchQuery = '';
  /// Active filter flags from the filter sheet, keyed by filter name.
  Map<String, dynamic> selectedFilters = {};
  /// Field the task list is currently grouped by, or null when ungrouped.
  String? selectedGroupBy;

  int get currentPage => _currentPage;

  int get itemsPerPage => _itemsPerPage;

  int get totalCount => _totalCount;

  /// Date granularity (for example day or month) when grouping by creation date.
  String? selectedCreationDateGroupUnit;
  /// Date granularity when grouping by assignment date.
  String? selectedAssignmentDateGroupUnit;
  /// Date granularity when grouping by last stage update date.
  String? selectedLastStageUpdateDateGroupUnit;
  /// Date granularity when grouping by deadline.
  String? selectedDeadlineDateGroupUnit;

  Map<int, String> _userNameCache = {};

  /// Read-only map of user id to name, used to resolve assignee names on tasks.
  Map<int, String> get userNameCache => Map.unmodifiable(_userNameCache);

  /// Ids of the task tags currently selected in the filter sheet.
  Set<int> tagIds = {};
  /// Tag records keyed by id, used to resolve names for [tagIds].
  Map<int, Map<String, dynamic>> tagMap = {};

  /// Expanded/collapsed state of each group header in the grouped list.
  Map<String, bool> groupExpanded = {};

  AppError? _error;

  // Dashboard-specific state — isolated from TaskListScreen's _tasks / _isLoading
  List<TaskModel> _dashboardTasks = [];
  bool _isDashboardTasksLoading = false;

  // Cached Odoo version flag so we don't re-probe on every dashboard visit.
  bool? _cachedIsOdoo18;

  // Offline support
  bool _isOfflineMode = false;
  String? _lastQuickFilter = 'my_tasks';
  StreamSubscription<bool>? _connectivitySub;

  // Race-condition guard: monotonically-increasing counter; each fetch captures
  // its own generation and abandons writes if a newer fetch has started.
  int _fetchGeneration = 0;
  String? _tasksForFilter = 'my_tasks';

  static const String _cacheKeyPrefix = 'task_cache_';
  static const String _cacheKeyUsers = 'task_cache_users';

  /// Structured error from the last list fetch, shown by the error/offline screens.
  AppError? get error => _error;
  /// The quick filter whose results [tasks] currently holds or is loading.
  String? get tasksForFilter => _tasksForFilter;
  /// The most recently requested quick filter (`my_tasks`, `overdue`, `today`, `sub_tasks`, ...).
  String? get lastQuickFilter => _lastQuickFilter;

  // True only during a user-initiated refresh (same-tab tap / pull-to-refresh).
  // Drives the shimmer placeholder even when cached data is already on screen,
  // without affecting silent background refreshes (resume / connectivity).
  bool _isRefreshing = false;
  /// True only during a user-initiated refresh, so the shimmer shows even over cached data.
  bool get isRefreshing => _isRefreshing;

  // Quick filters whose last successful load (no search / filters) returned
  // NO tasks. Lets the UI show the "no data" screen straight away instead of
  // flashing a skeleton every time that tab is opened or refreshed.
  final Set<String?> _knownEmptyFilters = {};

  /// True when [filter]'s last load was empty and nothing narrows the list now
  /// (search / filters), so a skeleton would only flicker before the same
  /// "no data" screen.
  bool isKnownEmpty(String? filter) =>
      _error == null &&
      _searchQuery.isEmpty &&
      selectedFilters.isEmpty &&
      _knownEmptyFilters.contains(filter);

  /// Tasks shown on the dashboard, kept separate from [tasks].
  List<TaskModel> get dashboardTasks => _dashboardTasks;
  /// Whether the dashboard task fetch is in flight.
  bool get isDashboardTasksLoading => _isDashboardTasksLoading;
  /// True when tasks are served from the Hive cache because there is no connectivity.
  bool get isOfflineMode => _isOfflineMode;

  /// Listens for connectivity changes and re-fetches the last quick filter when the device comes back online after being offline.
  TaskProvider() {
    // When connectivity is restored, auto-resync the last viewed filter.
    _connectivitySub = ConnectivityService.instance.onInternetChanged.listen((isOnline) {
      if (isOnline && _isOfflineMode) {
        fetchAllTasks(quickFilter: _lastQuickFilter, forceRefresh: true);
      }
    });
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  // ── Cache helpers ──────────────────────────────────────────────────────────

  // Per-page cache key: task_cache_<filter>_p<page>
  String _cacheKey(String? filter, [int? page]) =>
      '$_cacheKeyPrefix${filter ?? 'all'}_p${page ?? _currentPage}';

  // Separate key to persist the server-side total count across sessions.
  String _cacheTotalKey(String? filter) =>
      '$_cacheKeyPrefix${filter ?? 'all'}_total';

  Future<void> _saveTasksToCache(String? filter) async {
    try {
      final taskJsonList = _tasks.map((t) => t.toJson()).toList();
      HiveService.tasks.put(_cacheKey(filter), jsonEncode(taskJsonList));
      HiveService.tasks.put(_cacheTotalKey(filter), _totalCount.toString());
      HiveService.tasks.put(
        _cacheKeyUsers,
        jsonEncode(_userNameCache.map((k, v) => MapEntry(k.toString(), v))),
      );
    } catch (_) {
      // Intentionally ignored.
    }
  }

  Future<bool> _loadTasksFromCache(String? filter) async {
    try {
      final usersJson = HiveService.tasks.get(_cacheKeyUsers);
      if (usersJson != null) {
        final raw = jsonDecode(usersJson) as Map<String, dynamic>;
        _userNameCache = raw.map((k, v) => MapEntry(int.parse(k), v as String));
      }
      // Restore total count so pagination controls are correct while loading.
      final totalStr = HiveService.tasks.get(_cacheTotalKey(filter));
      if (totalStr != null) _totalCount = int.tryParse(totalStr) ?? _totalCount;

      final tasksJson = HiveService.tasks.get(_cacheKey(filter));
      if (tasksJson == null) return false;
      final list = jsonDecode(tasksJson) as List<dynamic>;
      _tasks = list
          .map((e) => TaskModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return _tasks.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  /// Silently fetches tasks for [filters] and caches them without touching
  /// [_tasks], [_isLoading], or [_error]. Called at startup to pre-warm
  /// the cache so all tabs show data instantly on first switch.
  Future<void> prefetchFiltersInBackground(List<String?> filters) async {
    for (final filter in filters) {
      // Background pre-warm only targets page 0.
      if (HiveService.tasks.get(_cacheKey(filter, 0)) != null) continue;
      unawaited(_cacheFilterInBackground(filter));
    }
  }

  Future<void> _cacheFilterInBackground(String? filter) async {
    try {
      final hasInternet = await ConnectivityService.instance.hasInternetAccess();
      if (!hasInternet) return;

      final session = await OdooSessionManager.getCurrentSession();
      if (session == null) return;

      // Version probe (same as fetchAllTasks)
      bool isOdoo18;
      try {
        await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'project.task',
          'method': 'search',
          'args': [
            [
              ['user_ids', '!=', false],
            ],
          ],
          'kwargs': {'limit': 1},
        });
        isOdoo18 = true;
      } catch (e) {
        isOdoo18 = !_isInvalidFieldError(e);
      }

      // Build domain for the filter
      final List<dynamic> domain = [
        ['active', '=', true],
      ];
      if (filter == 'my_tasks') {
        if (isOdoo18) {
          domain.add(['user_ids', 'in', [session.userId]]);
        } else {
          domain.add(['user_id', '=', session.userId]);
          domain.add(['user_id', '!=', 1]);
        }
      } else if (filter == 'sub_tasks') {
        domain.add(['parent_id', '!=', false]);
        if (isOdoo18) {
          domain.add(['user_ids', 'in', [session.userId]]);
        } else {
          domain.add(['user_id', '=', session.userId]);
        }
      } else {
        // All Tasks
        if (!isOdoo18) domain.add(['user_id', '!=', 1]);
      }

      final taskIds = await OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'project.task',
        'method': 'search',
        'args': [domain],
        'kwargs': {'limit': 100},
      });

      if (taskIds is! List || taskIds.isEmpty) return;
      final ids = List<int>.from(taskIds);

      final fields = isOdoo18
          ? ['id', 'name', 'project_id', 'stage_id', 'user_ids', 'priority', 'date_deadline', 'parent_id']
          : ['id', 'name', 'project_id', 'stage_id', 'user_id', 'priority', 'date_deadline', 'parent_id'];

      const batchSize = 100;
      final List<dynamic> allResults = [];
      for (int start = 0; start < ids.length; start += batchSize) {
        final batchIds = ids.sublist(
          start,
          (start + batchSize > ids.length) ? ids.length : start + batchSize,
        );
        final batchResult = await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'project.task',
          'method': 'read',
          'args': [batchIds, fields],
          'kwargs': {},
        });
        if (batchResult is List) allResults.addAll(batchResult);
      }

      if (allResults.isEmpty) return;

      final tasks = allResults.cast<Map<String, dynamic>>().map((json) {
        json['tags'] = <Map<String, dynamic>>[];
        return TaskModel.fromOdoo(json);
      }).toList();

      final taskJsonList = tasks.map((t) => t.toJson()).toList();
      HiveService.tasks.put(_cacheKey(filter, 0), jsonEncode(taskJsonList));

    } catch (_) {
      // Intentionally ignored.
    }
  }

  /// Expands or collapses the group named [groupName] in the grouped list.
  void toggleGroup(String groupName) {
    groupExpanded[groupName] = !(groupExpanded[groupName] ?? false);
    notifyListeners();
  }

  /// Loads the user id to name map into [userNameCache] once; later calls are no-ops.
  Future<void> loadUserNames() async {
    if (_userNameCache.isNotEmpty) return;

    try {
      final users = await fetchUsers();
      _userNameCache = {
        for (var user in users)
          if (user['id'] != null)
            user['id'] as int: user['name']?.toString() ?? 'Unknown User',
      };
      notifyListeners();
    } catch (_) {
      // Intentionally ignored.
    }
  }

  /// Resets the current page to the first page without fetching.
  void resetPage() {
    _currentPage = 0;
  }

  /// Advance to the next page: fetch that page from Odoo (or fall back to
  /// the Hive cache when offline), then notify listeners.
  Future<void> nextPage({String? filter}) async {
    if ((_currentPage + 1) * _itemsPerPage >= _totalCount) return;
    _currentPage++;
    // forceRefresh so this can't be silently dropped by the `_isLoading`
    // guard in fetchAllTasks — without it, a double-tap on Next while the
    // first page change is still loading would mutate _currentPage twice
    // but the second fetchAllTasks() call would bail out immediately.
    await fetchAllTasks(
      quickFilter: _lastQuickFilter,
      showShimmer: true,
      forceRefresh: true,
      page: _currentPage,
    );
  }

  /// Moves to the previous page of the last quick filter, if there is one. [filter] is currently unused.
  Future<void> previousPage({String? filter}) async {
    if (_currentPage == 0) return;
    _currentPage--;
    await fetchAllTasks(
      quickFilter: _lastQuickFilter,
      showShimmer: true,
      forceRefresh: true,
      page: _currentPage,
    );
  }

  /// Loads a page of tasks across all projects for a quick filter (`my_tasks`,
  /// `overdue`, `today`, `sub_tasks` or none), combined with [search], [filters]
  /// and [groupBy]. Serves cached data first, then refreshes from Odoo; falls back
  /// to the cache when offline. [forceRefresh] bypasses the in-flight guard and
  /// resets to the first page unless [page] is given; [showShimmer] shows the
  /// skeleton even over cached data. Superseded requests are discarded.
  Future<void> fetchAllTasks({
    bool forceRefresh = false,
    bool showShimmer = false,
    String? quickFilter,
    Map<String, dynamic>? filters,
    String? groupBy,
    String? search,
    int? page,
  }) async {
    _error = null;

    if (_isLoading && !forceRefresh) return;

    _errorMessage = null;

    // User-initiated refresh: surface the shimmer even over cached data.
    if (showShimmer) {
      _isRefreshing = true;
      notifyListeners();
    }

    if (filters != null) selectedFilters = filters;
    if (groupBy != null) selectedGroupBy = groupBy;
    if (search != null) _searchQuery = search;

    // An explicit page wins over forceRefresh's/search's reset-to-0 —
    // nextPage()/previousPage() pass both forceRefresh and page, and that
    // must land on the requested page rather than snapping back to 0.
    // forceRefresh on its own (e.g. a company switch, or any other
    // forced reload without an explicit page) always resets to page 0 —
    // this was previously missing here (unlike ProjectProvider and
    // TimesheetProvider), so switching accounts while sitting on e.g.
    // page 3 of a 40-item page size would re-fetch with that same stale
    // offset against the new account's (possibly much smaller) dataset,
    // landing on an out-of-range empty page instead of page 0.
    if (page != null) {
      _currentPage = page;
    } else if (forceRefresh || search != null) {
      _currentPage = 0;
    }

    _lastQuickFilter = quickFilter;
    _tasksForFilter = quickFilter; // immediately signal which filter is loading
    final gen = ++_fetchGeneration;

    // ── Stale-while-revalidate: load cache before triggering shimmer ──────────
    final hadCachedData = await _loadTasksFromCache(quickFilter);
    if (gen != _fetchGeneration) return; // tab switched during cache load
    if (hadCachedData) {
      notifyListeners(); // Serve cached data immediately — no shimmer
    }

    // Shimmer only when no cached data exists (true first open per filter)
    _isLoading = !hadCachedData;
    notifyListeners();

    // ── Offline gate ─────────────────────────────────────────────────────────
    final hasInternet = await ConnectivityService.instance.hasInternetAccess();
    if (!hasInternet) {
      _isOfflineMode = true;
      if (!hadCachedData && _tasks.isEmpty) {
        _error = AppError(
          title: 'You are offline',
          subtitle: 'No cached data available. Connect to the internet and try again.',
        );
      }
      _isLoading = false;
      _isRefreshing = false;
      notifyListeners();
      return;
    }
    // ─────────────────────────────────────────────────────────────────────────

    _isOfflineMode = false;
    await loadUserNames();

    try {
      final session = await OdooSessionManager.getCurrentSession();

      final prefs = await SharedPreferences.getInstance();
      final cachedUserId = prefs.getInt('userId') ?? 0;

      // Build domain based on quickFilter and selectedFilters
      List<dynamic> buildDomain({required bool isOdoo18}) {
        final List<dynamic> localDomain = [];

        if (_searchQuery.isNotEmpty) {
          localDomain.add('|');
          localDomain.add(['name', 'ilike', _searchQuery]);
          localDomain.add(['project_id.name', 'ilike', _searchQuery]);
        }

        if (quickFilter == 'my_tasks' && session != null) {
          if (isOdoo18) {
            localDomain.add(['user_ids', 'in', [session.userId]]);
          } else {
            localDomain.add(['user_id', '=', session.userId]);
          }
        } else if (quickFilter == 'overdue') {
          final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
          localDomain.add(['date_deadline', '<', today]);
        } else if (quickFilter == 'today') {
          // date_deadline is a Datetime: '=' with a date-only string only
          // matches midnight, so use a [today, tomorrow) range.
          final now = DateTime.now();
          final fmtDay = DateFormat('yyyy-MM-dd');
          localDomain.add(['date_deadline', '>=', fmtDay.format(now)]);
          localDomain.add([
            'date_deadline',
            '<',
            fmtDay.format(now.add(const Duration(days: 1))),
          ]);
        } else if (quickFilter == 'sub_tasks') {
          localDomain.add(['parent_id', '!=', false]);
          if (session != null) {
            if (isOdoo18) {
              localDomain.add(['user_ids', 'in', [session.userId]]);
            } else {
              localDomain.add(['user_id', '=', session.userId]);
            }
          }
        }

        bool showArchived = false;
        List filterConditions = [];
        List statusConditions = [];

        selectedFilters.forEach((filterKey, isActive) {
          if (isActive == true) {
            switch (filterKey) {
              case 'my_task':
                if (cachedUserId != 0) {
                  if (isOdoo18) {
                    filterConditions.add(['user_ids', 'in', [cachedUserId]]);
                  } else {
                    filterConditions.add(['user_id', '=', cachedUserId]);
                  }
                }
                break;
              case 'followed':
                filterConditions.add(['message_is_follower', '=', true]);
                break;
              case 'un_assign':
                if (isOdoo18) {
                  filterConditions.add(['user_ids', '=', false]);
                } else {
                  filterConditions.add(['user_id', '=', false]);
                }
                break;
              case 'private_task':
                filterConditions.add(['project_id', '=', false]);
                break;
              case 'open_task':
                if (isOdoo18) {
                  statusConditions.add([
                    'state', 'in',
                    ['01_in_progress', '02_changes_requested', '03_approved', '04_waiting_normal'],
                  ]);
                }
                break;
              case 'close_task':
                if (isOdoo18) {
                  statusConditions.add([
                    'state', 'in', ['1_done', '1_canceled'],
                  ]);
                }
                break;
              case 'archived':
                showArchived = true;
                break;
              default:
                break;
            }
          }
        });

        if (showArchived) {
          localDomain.add(['active', '=', false]);
        } else {
          localDomain.add(['active', '=', true]);
        }

        // Global OdooBot filter — use version-appropriate field
        if (isOdoo18) {
          // In Odoo 17+, user_id doesn't exist, skip OdooBot filter
          // (OdooBot typically doesn't have tasks assigned via user_ids)
        } else {
          localDomain.add(['user_id', '!=', 1]);
        }

        // Each of these is an independent, unrelated criterion (assignment,
        // followed, private, my task) rather than alternate values of one
        // field, so checking more of them should narrow the results (AND)
        // — unlike statusConditions below, which are alternate values of
        // the single "state" field and are correctly OR'd. Odoo ANDs
        // consecutive top-level domain terms implicitly, so plain
        // concatenation is all that's needed here.
        if (filterConditions.isNotEmpty) {
          localDomain.addAll(filterConditions);
        }

        if (statusConditions.isNotEmpty) {
          if (statusConditions.length == 1) {
            localDomain.add(statusConditions.first);
          } else {
            localDomain.addAll(List.filled(statusConditions.length - 1, '|'));
            localDomain.addAll(statusConditions);
          }
        }

        return localDomain;
      }

      // Detect actual Odoo version for project.task field compatibility.
      // Note: server_version can be unreliable (e.g. reports "16" but runs Odoo 19).
      // Probe: if 'state' field exists on project.task, it's Odoo 17+ (state was added in 17).
      bool isServer18;
      try {
        // Quick probe: search with state field to detect Odoo 17+
        await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'project.task',
          'method': 'search',
          'args': [[['state', '!=', false]]],
          'kwargs': {'limit': 1},
        });
        isServer18 = true;
      } catch (e) {
        isServer18 = !_isInvalidFieldError(e);
      }

      // Build the domain once
      final localDomain = buildDomain(isOdoo18: isServer18);

      // Get server-side total count so pagination controls are always accurate.
      try {
        final countResult = await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'project.task',
          'method': 'search_count',
          'args': [localDomain],
          'kwargs': {},
        });
        if (countResult is int) {
          _totalCount = countResult;
        }
      } catch (_) {
        // Intentionally ignored.
      }

      // Define field sets from most complete to minimal
      final List<List<String>> fieldAttempts = isServer18
          ? [
              ['id', 'name', 'project_id', 'stage_id', 'tag_ids', 'partner_id',
               'company_id', 'create_date', 'date_deadline', 'user_ids', 'state',
               'milestone_id', 'date_assign', 'date_last_stage_update',
               'priority', 'description', 'parent_id', 'allocated_hours', 'effective_hours', 'create_uid'],
              ['id', 'name', 'project_id', 'stage_id', 'user_ids', 'state',
               'date_deadline', 'priority', 'parent_id'],
              ['id', 'name', 'project_id', 'stage_id', 'user_ids', 'parent_id'],
              ['id', 'name', 'project_id', 'user_ids', 'parent_id'],
            ]
          : [
              ['id', 'name', 'project_id', 'stage_id', 'tag_ids', 'partner_id',
               'company_id', 'create_date', 'date_deadline', 'user_id',
               'kanban_state', 'priority', 'description', 'parent_id', 'allocated_hours', 'effective_hours', 'create_uid'],
              ['id', 'name', 'project_id', 'stage_id', 'user_id', 'kanban_state',
               'date_deadline', 'priority', 'parent_id'],
              ['id', 'name', 'project_id', 'stage_id', 'user_id', 'parent_id'],
              ['id', 'name', 'project_id', 'user_id', 'parent_id'],
              ['id', 'name', 'project_id', 'parent_id'],
            ];

      dynamic taskResult;
      List<String>? usedFields;

      // Fetch only the current page from the server (server-side pagination).
      final pageOffset = _currentPage * _itemsPerPage;
      try {
        final taskIds = await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'project.task',
          'method': 'search',
          'args': [localDomain],
          'kwargs': {'offset': pageOffset, 'limit': _itemsPerPage},
        });

        if (taskIds is List && taskIds.isNotEmpty) {
          final ids = List<int>.from(taskIds);

          // Read in batches of 100 to avoid overloading the server
          const batchSize = 100;
          for (int i = 0; i < fieldAttempts.length; i++) {
            try {
              final fields = fieldAttempts[i];
              final List allResults = [];
              for (int start = 0; start < ids.length; start += batchSize) {
                final batchIds = ids.sublist(
                  start,
                  (start + batchSize > ids.length) ? ids.length : start + batchSize,
                );
                final batchResult = await OdooSessionManager.safeCallKwWithoutCompany({
                  'model': 'project.task',
                  'method': 'read',
                  'args': [batchIds, fields],
                  'kwargs': {},
                });
                if (batchResult is List) {
                  allResults.addAll(batchResult);
                }
              }
              taskResult = allResults;
              usedFields = fields;
              break;
            } catch (e) {
              if (i == fieldAttempts.length - 1) rethrow;
            }
          }
        } else {
          taskResult = [];
          _totalCount = 0;
        }
      } catch (searchError) {

        // Fallback: fetch current page with empty domain, filter client-side.

        // Get total count from the empty domain for accurate pagination.
        try {
          final fbCount = await OdooSessionManager.safeCallKwWithoutCompany({
            'model': 'project.task',
            'method': 'search_count',
            'args': [[]],
            'kwargs': {},
          });
          if (fbCount is int) _totalCount = fbCount;
        } catch (_) {}

        final allIds = await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'project.task',
          'method': 'search',
          'args': [[]],
          'kwargs': {'offset': pageOffset, 'limit': _itemsPerPage},
        });

        if (allIds is List && allIds.isNotEmpty) {
          final ids = List<int>.from(allIds);
          taskResult = await OdooSessionManager.safeCallKwWithoutCompany({
            'model': 'project.task',
            'method': 'read',
            'args': [ids, ['id', 'name', 'project_id', 'user_ids', 'stage_id']],
            'kwargs': {},
          });
          usedFields = ['id', 'name', 'project_id', 'user_ids', 'stage_id'];

          // Client-side filter for my_tasks
          if (quickFilter == 'my_tasks' && session != null) {
            taskResult = (taskResult as List).where((t) {
              // Check user_ids (Odoo 17+) and user_id (Odoo 16)
              final uids = t['user_ids'];
              if (uids is List && uids.contains(session.userId)) return true;
              final uid = t['user_id'];
              if (uid is List && uid.isNotEmpty) return uid[0] == session.userId;
              if (uid is int) return uid == session.userId;
              return false;
            }).toList();
          }
        } else {
          taskResult = [];
        }
      }

      if (taskResult is List) {
        // Try to fetch tags (non-critical, wrapped in try-catch)
        if (usedFields != null && usedFields.contains('tag_ids')) {
          try {
            for (var task in taskResult) {
              if (task['tag_ids'] is List) {
                tagIds.addAll(List<int>.from(task['tag_ids']));
              }
            }
            if (tagIds.isNotEmpty) {
              final tagResult = await OdooSessionManager.safeCallKw({
                'model': 'project.tags',
                'method': 'search_read',
                'args': [],
                'kwargs': {
                  'domain': [['id', 'in', tagIds.toList()]],
                  'fields': ['id', 'name', 'color'],
                },
              });
              if (tagResult is List) {
                for (var tag in tagResult) {
                  tagMap[tag['id']] = tag;
                }
              }
            }
          } catch (_) {
            // Intentionally ignored.
          }
        }

        if (gen != _fetchGeneration) return; // discard stale network response
        _tasks = taskResult.map<TaskModel>((json) {
          List<TaskTag> tags = [];
          if (json['tag_ids'] is List) {
            tags = (json['tag_ids'] as List)
                .where((id) => tagMap.containsKey(id))
                .map((id) => TaskTag.fromJson(tagMap[id]!))
                .toList();
          }
          json['tags'] = tags
              .map((e) => {'id': e.id, 'name': e.name, 'color': e.color})
              .toList();
          return TaskModel.fromOdoo(json);
        }).toList();

        _resolveTaskUserNames(_tasks);
      } else {
        _tasks = [];
      }

      // Total count already set from search_read response 'length'
      // Fallback if not set
      if (_totalCount == 0 && _tasks.isNotEmpty) {
        _totalCount = _tasks.length;
      }

      // Always persist to Hive so the cache stays truthful — even an empty
      // result must overwrite stale data from a previous fetch.
      await _saveTasksToCache(quickFilter);
    } catch (e) {
      // Swallow silently if cached data is already visible
      if (_tasks.isEmpty) {
        _error = mapError(e);
        _errorMessage = _error!.subtitle;
      }
    } finally {
      if (gen == _fetchGeneration) {
        // Remember whether this (unfiltered) load came back empty.
        if (_error == null && _searchQuery.isEmpty && selectedFilters.isEmpty) {
          if (_tasks.isEmpty) {
            _knownEmptyFilters.add(_tasksForFilter);
          } else {
            _knownEmptyFilters.remove(_tasksForFilter);
          }
        }
        _isLoading = false;
        _isRefreshing = false;
        notifyListeners();
      }
    }
  }

  /// Fetches a small set of "my tasks" for the Dashboard only.
  /// Writes to [_dashboardTasks] / [_isDashboardTasksLoading] — never touches
  /// [_tasks] or [_isLoading], so Dashboard fetches cannot contaminate
  /// the TaskListScreen state.
  Future<void> fetchDashboardTasks({bool forceRefresh = false}) async {
    if (_isDashboardTasksLoading && !forceRefresh) return;

    // Stale-while-revalidate: only show shimmer on first load (no data yet).
    // If cached data exists, refresh silently in the background.
    final bool silent = _dashboardTasks.isNotEmpty;
    if (!silent) {
      _isDashboardTasksLoading = true;
      notifyListeners();
    }

    try {
      await loadUserNames();

      final session = await OdooSessionManager.getCurrentSession();
      if (session == null) {
        if (!silent) _dashboardTasks = [];
        return;
      }

      // Re-use the cached version flag; probe only once per app session.
      if (_cachedIsOdoo18 == null) {
        try {
          await OdooSessionManager.safeCallKwWithoutCompany({
            'model': 'project.task',
            'method': 'search',
            'args': [[['user_ids', '!=', false]]],
            'kwargs': {'limit': 1},
          });
          _cachedIsOdoo18 = true;
        } catch (e) {
          // Only a missing-field error proves "Odoo 16"; a network or access
          // error says nothing, so don't cache it and assume 17+.
          if (_isInvalidFieldError(e)) _cachedIsOdoo18 = false;
        }
      }
      final bool isOdoo18 = _cachedIsOdoo18 ?? true;

      final List<dynamic> domain = [
        ['active', '=', true],
        if (isOdoo18) ['user_ids', 'in', [session.userId]]
        else ['user_id', '=', session.userId],
      ];

      final taskIds = await OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'project.task',
        'method': 'search',
        'args': [domain],
        'kwargs': {'limit': 10},
      });

      if (taskIds is List && taskIds.isNotEmpty) {
        final ids = List<int>.from(taskIds);
        final fields = isOdoo18
            ? ['id', 'name', 'project_id', 'stage_id', 'user_ids', 'state',
               'date_deadline', 'priority', 'parent_id']
            : ['id', 'name', 'project_id', 'stage_id', 'user_id', 'kanban_state',
               'date_deadline', 'priority', 'parent_id'];

        dynamic result;
        try {
          result = await OdooSessionManager.safeCallKwWithoutCompany({
            'model': 'project.task',
            'method': 'read',
            'args': [ids, fields],
            'kwargs': {},
          });
        } catch (_) {
          result = await OdooSessionManager.safeCallKwWithoutCompany({
            'model': 'project.task',
            'method': 'read',
            'args': [ids, ['id', 'name', 'project_id', 'stage_id', 'parent_id']],
            'kwargs': {},
          });
        }

        if (result is List) {
          _dashboardTasks = result.map<TaskModel>((json) => TaskModel.fromOdoo(json)).toList();
          _resolveTaskUserNames(_dashboardTasks);
        } else {
          _dashboardTasks = [];
        }
      } else {
        _dashboardTasks = [];
      }
    } catch (e) {
      if (!silent) _dashboardTasks = [];
    } finally {
      _isDashboardTasksLoading = false;
      notifyListeners();
    }
  }

  /// Loads the tasks of project [projectId] into [tasks] (paged, honouring the
  /// current search and filters). Switching projects clears the previous project's
  /// tasks first. [filter] is an optional quick filter.
  Future<void> fetchTasks(
    int projectId, {
    bool forceRefresh = false,
    String? filter,
  }) async {
    if (_isLoading && !forceRefresh) return;

    _isLoading = true;
    _errorMessage = null;

    // Clear stale tasks immediately when switching to a different project so
    // the previous project's tasks never appear while the new fetch is loading.
    if (_currentProjectId != projectId) {
      _tasks = [];
      _totalCount = 0;
      _currentProjectId = projectId;
    }

    await loadUserNames();

    notifyListeners();

    try {
      final session = await OdooSessionManager.getCurrentSession();

      // Build domain — avoid user_id field which doesn't exist in Odoo 17+
      final List<dynamic> baseDomain = [
        ['project_id', '=', projectId],
        ['active', '=', true],
      ];

      // Probe for Odoo 17+ the same way as fetchAllTasks
      bool isServer18;
      try {
        await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'project.task',
          'method': 'search',
          'args': [[['user_ids', '!=', false]]],
          'kwargs': {'limit': 1},
        });
        isServer18 = true;
      } catch (e) {
        isServer18 = !_isInvalidFieldError(e);
        baseDomain.add(['user_id', '!=', 1]);
      }

      // Build task domain
      final List<dynamic> taskDomain = List.from(baseDomain);
      if (filter == 'my_tasks' && session != null) {
        if (isServer18) {
          taskDomain.add(['user_ids', 'in', [session.userId]]);
        } else {
          taskDomain.add(['user_id', '=', session.userId]);
        }
      }

      // Field attempts from most complete to minimal
      final fieldAttempts = isServer18
          ? [
              ['id', 'name', 'project_id', 'stage_id', 'user_ids', 'state',
               'date_deadline', 'priority', 'description', 'parent_id',
               'child_ids', 'tag_ids', 'allocated_hours', 'effective_hours', 'create_uid'],
              ['id', 'name', 'project_id', 'stage_id', 'user_ids', 'state',
               'date_deadline', 'priority', 'create_uid'],
              ['id', 'name', 'project_id', 'stage_id', 'user_ids', 'create_uid'],
              ['id', 'name', 'project_id', 'create_uid'],
            ]
          : [
              ['id', 'name', 'project_id', 'stage_id', 'user_id', 'user_ids', 'kanban_state',
               'date_deadline', 'priority', 'description', 'parent_id',
               'child_ids', 'tag_ids', 'create_uid'],
              ['id', 'name', 'project_id', 'stage_id', 'user_id', 'user_ids', 'kanban_state',
               'date_deadline', 'priority', 'create_uid'],
              ['id', 'name', 'project_id', 'stage_id', 'user_id', 'user_ids', 'create_uid'],
              ['id', 'name', 'project_id', 'stage_id', 'user_id', 'create_uid'],
              ['id', 'name', 'project_id', 'stage_id', 'user_ids', 'create_uid'],
              ['id', 'name', 'project_id', 'create_uid'],
            ];

      // Step 1: search for task IDs
      final taskIds = await OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'project.task',
        'method': 'search',
        'args': [taskDomain],
        'kwargs': {'order': 'id DESC'},
      });

      dynamic result;
      if (taskIds is List && taskIds.isNotEmpty) {
        final ids = List<int>.from(taskIds);
        // Step 2: read field data
        for (int i = 0; i < fieldAttempts.length; i++) {
          try {
            result = await OdooSessionManager.safeCallKwWithoutCompany({
              'model': 'project.task',
              'method': 'read',
              'args': [ids, fieldAttempts[i]],
              'kwargs': {},
            });
            break;
          } catch (e) {
            if (i == fieldAttempts.length - 1) rethrow;
          }
        }
        _totalCount = ids.length;
      }

      if (result is List) {
        _tasks = result.map((json) => TaskModel.fromOdoo(json)).toList();
        _resolveTaskUserNames(_tasks);
      } else {
        _tasks = [];
        _totalCount = 0;
      }
    } catch (e) {
      _error = mapError(e);
      _errorMessage = _error!.subtitle;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Returns the active subtasks of task [parentId], or an empty list on failure.
  Future<List<TaskModel>> fetchSubtasks(int parentId) async {
    try {
      await loadUserNames();
      final subtaskDomain = [
        ['parent_id', '=', parentId],
        ['active', '=', true],
      ];
      final subtaskIds = await OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'project.task',
        'method': 'search',
        'args': [subtaskDomain],
        'kwargs': {},
      });

      dynamic result;
      if (subtaskIds is List && subtaskIds.isNotEmpty) {
        final ids = List<int>.from(subtaskIds);
        try {
          result = await OdooSessionManager.safeCallKwWithoutCompany({
            'model': 'project.task', 'method': 'read',
            'args': [ids, ['id', 'name', 'project_id', 'user_ids', 'stage_id',
                'date_deadline', 'priority', 'state', 'description', 'parent_id', 'child_ids', 'tag_ids', 'create_uid']],
            'kwargs': {},
          });
        } catch (e) {
          try {
            result = await OdooSessionManager.safeCallKwWithoutCompany({
              'model': 'project.task', 'method': 'read',
              'args': [ids, ['id', 'name', 'project_id', 'user_id', 'stage_id',
                  'date_deadline', 'priority', 'kanban_state', 'description', 'parent_id']],
              'kwargs': {},
            });
          } catch (e2) {
            result = await OdooSessionManager.safeCallKwWithoutCompany({
              'model': 'project.task', 'method': 'read',
              'args': [ids, ['id', 'name', 'project_id', 'stage_id']],
              'kwargs': {},
            });
          }
        }
      }

      if (result is List) {
        final subtasks = result.map((json) => TaskModel.fromOdoo(json)).toList();
        _resolveTaskUserNames(subtasks);
        return subtasks;
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Returns all active tasks of project [projectId] (unpaged), or an empty list on failure.
  Future<List<TaskModel>> fetchTasksForProject(int projectId) async {
    try {
      await loadUserNames();

      final List<dynamic> localDomain = [
        ['project_id', '=', projectId],
        ['active', '=', true],
      ];

      // Runtime field detection: Odoo 17+ replaced the scalar `user_id` on
      // project.task with the many2many `user_ids`. The server's reported
      // version string is unreliable (e.g. a cached session may report 16
      // when running against an Odoo 19 backend), so we feature-detect
      // instead by trying the modern field list first and falling back on
      // rejection.
      const modernFields = <String>[
        'id',
        'name',
        'project_id',
        'stage_id',
        'date_deadline',
        'priority',
        'user_ids',
        'state',
        'create_uid',
      ];
      const legacyFields = <String>[
        'id',
        'name',
        'project_id',
        'stage_id',
        'date_deadline',
        'priority',
        'user_id',
        'kanban_state',
      ];

      final taskIds = await OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'project.task',
        'method': 'search',
        'args': [localDomain],
        'kwargs': {'order': 'id DESC'},
      });

      dynamic result;
      if (taskIds is List && taskIds.isNotEmpty) {
        final ids = List<int>.from(taskIds);
        Future<dynamic> tryRead(List<String> fields) async {
          return await OdooSessionManager.safeCallKwWithoutCompany({
            'model': 'project.task',
            'method': 'read',
            'args': [ids, fields],
            'kwargs': {},
          });
        }

        try {
          result = await tryRead(modernFields);
        } catch (_) {
          try {
            result = await tryRead(legacyFields);
          } catch (_) {
            result = await tryRead(const [
              'id',
              'name',
              'project_id',
              'stage_id',
            ]);
          }
        }
      }

      if (result is List) {
        final tasks = result.map((json) => TaskModel.fromOdoo(json)).toList();
        _resolveTaskUserNames(tasks);
        return tasks;
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Reads a single task by id with fallback field sets for different Odoo versions. Returns null on failure.
  Future<TaskModel?> fetchTaskById(int taskId) async {
    try {
      await loadUserNames();
      Future<dynamic> tryRead(List<String> fields) async {
        // Record-scoped: a task of another company the user belongs to must
        // stay readable (the company-less call only sees the default company).
        return await _onTask({
          'model': 'project.task',
          'method': 'read',
          'args': [[taskId], fields],
          'kwargs': {},
        }, taskId: taskId);
      }

      // Resilient field attempts for read
      final attempts = [
        // 1. Fullest set (v18 style)
        ['id', 'name', 'project_id', 'user_ids', 'stage_id',
            'date_deadline', 'priority', 'state', 'description', 'parent_id',
            'tag_ids', 'allocated_hours', 'effective_hours', 'create_uid'],
        // 2. Odoo 16 set with all common fields
        ['id', 'name', 'project_id', 'user_id', 'user_ids', 'stage_id',
            'date_deadline', 'priority', 'kanban_state', 'description', 'parent_id',
            'tag_ids', 'create_uid'],
        // 3. Fallback: Standard fields without extra modules (no tags/state)
        ['id', 'name', 'project_id', 'user_id', 'user_ids', 'stage_id',
            'date_deadline', 'priority', 'create_uid'],
        // 4. Critical set: Project and Assignee data
        ['id', 'name', 'project_id', 'stage_id', 'user_id', 'user_ids', 'create_uid'],
        // 5. Very basic: Keep ownership at least
        ['id', 'name', 'project_id', 'user_id', 'create_uid'],
        ['id', 'name', 'project_id', 'user_ids', 'create_uid'],
        ['id', 'name', 'project_id', 'create_uid'],
      ];

      dynamic result;
      for (var fields in attempts) {
        try {
          result = await tryRead(fields);
          break;
        } catch (_) {
          // Intentionally ignored.
        }
      }

      if (result is List && result.isNotEmpty) {
        final json = Map<String, dynamic>.from(result.first as Map);

        // Resolve tag_ids → full TaskTag objects so tags appear immediately
        // on re-open of the edit screen without requiring a full task reload.
        final rawTagIds = json['tag_ids'];
        if (rawTagIds is List && rawTagIds.isNotEmpty) {
          // tag_ids from read() is a flat int list: [5, 7]
          final ids = rawTagIds
              .map((t) => t is List ? t[0] as int : t as int)
              .toList();
          try {
            final tagResult = await OdooSessionManager.safeCallKw({
              'model': 'project.tags',
              'method': 'search_read',
              'args': [
                [
                  ['id', 'in', ids]
                ]
              ],
              'kwargs': {
                'fields': ['id', 'name', 'color'],
              },
            });
            if (tagResult is List) {
              json['tags'] = tagResult;
            }
          } catch (_) {
            // Intentionally ignored.
          }
        }

        var task = TaskModel.fromOdoo(json);
        final list = [task];
        _resolveTaskUserNames(list);
        return list.first;
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Returns the tasks with ids [dependencyIds] (a task's blocking dependencies), or an empty list when none or on failure.
  Future<List<TaskModel>> fetchBlockingTasks(List<int> dependencyIds) async {
    if (dependencyIds.isEmpty) return [];
    try {
      final result = await OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'project.task',
        'method': 'read',
        'args': [dependencyIds, ['id', 'name', 'state', 'stage_id']],
        'kwargs': {},
      });

      if (result is List) {
        return result.map((json) => TaskModel.fromOdoo(json)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  Future<Map<String, dynamic>> _normalizeValues(Map<String, dynamic> values) async {
    final newValues = Map<String, dynamic>.from(values);

    // Detect Odoo version for user field handling
    final session = await OdooSessionManager.getCurrentSession();
    final versionUtil = OdooVersionUtil(session?.odooSession.serverVersion ?? '');

    // User handling: Odoo 17+ uses user_ids (M2M command list), Odoo 16 uses user_id (M2O integer)
    if (newValues.containsKey('user_id')) {
      final userId = newValues['user_id'];
      if (!versionUtil.isLegacy) {
        if (userId != null && userId != false) {
          newValues['user_ids'] = [
            [6, 0, [userId]],
          ];
        } else {
          newValues['user_ids'] = [
            [5, 0, 0],
          ];
        }
        newValues.remove('user_id');
      }
      // For Odoo 16/legacy, keep user_id as-is
    } else if (newValues.containsKey('user_ids')) {
      final userIds = newValues['user_ids'];
      if (versionUtil.isLegacy) {
        // Map user_ids to user_id for legacy databases
        int? legacyUserId;
        if (userIds is List && userIds.isNotEmpty) {
          final firstCmd = userIds.first;
          if (firstCmd is List && firstCmd.length >= 3 && firstCmd[2] is List) {
            final ids = firstCmd[2] as List;
            if (ids.isNotEmpty) {
              legacyUserId = ids.first as int?;
            }
          } else if (userIds.first is int) {
            legacyUserId = userIds.first as int?;
          }
        }
        newValues['user_id'] = legacyUserId ?? false;
        newValues.remove('user_ids');
      }
    }

    // Many2one fields: Ensure they are integers or false
    final many2oneFields = ['project_id', 'stage_id', 'parent_id'];
    for (var field in many2oneFields) {
      if (newValues.containsKey(field)) {
        final val = newValues[field];
        if (val == null || val == false) {
          newValues[field] = false;
        } else if (val is String) {
          newValues[field] = int.tryParse(val) ?? false;
        }
      }
    }

    // Odoo 17+ hides subtasks from the project's task list view by defaulting
    // display_in_project=False whenever parent_id is set. Force it back to
    // true so the task remains visible in the backend project view. Don't
    // gate this on versionUtil because server_version is unreliable (can
    // report '16' on a 17/18 server); older Odoo versions that lack the
    // field are handled by the retry in createTask.
    if (newValues['parent_id'] is int) {
      newValues['display_in_project'] = true;
    }

    // Priority: Ensure it is a string representation. We do not cap it here.
    // If the backend doesn't support '2' or '3', we catch the RPC failure
    // during create/write and cap it dynamically.
    if (newValues.containsKey('priority')) {
      newValues['priority'] = newValues['priority'].toString();
    }

    // Recurrence field compatibility - Odoo 15+ uses recurring_task
    if (newValues.containsKey('is_recurring')) {
       newValues['recurring_task'] = newValues['is_recurring'];
    }

    // Remove any remaining nulls to be safe
    newValues.removeWhere((key, value) => value == null);

    return newValues;
  }

  /// Creates a task from [values] (Odoo field values, normalised and retried for
  /// older servers). Returns the new task id, or null on failure with [errorMessage] set.
  Future<int?> createTask(Map<String, dynamic> values) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final normalized = await _normalizeValues(values);
      dynamic result;
      try {
        result = await OdooSessionManager.safeCallKw({
          'model': 'project.task',
          'method': 'create',
          'args': [normalized],
          'kwargs': {},
        });
      } catch (e) {
        // Fallback strategies:
        // 1. If priority is 2 or 3, retry with priority capped to 1.
        if (result == null && normalized.containsKey('priority') &&
            (normalized['priority'] == '2' || normalized['priority'] == '3')) {
          final retryPriority = Map<String, dynamic>.from(normalized)
            ..['priority'] = '1';
          try {
            result = await OdooSessionManager.safeCallKw({
              'model': 'project.task',
              'method': 'create',
              'args': [retryPriority],
              'kwargs': {},
            });
            if (result != null) {
              normalized['priority'] = '1';
            }
          } catch (_) {}
        }

        // 2. If it has display_in_project, retry without it (Odoo 16 or custom modules lacking it).
        if (result == null && normalized.containsKey('display_in_project')) {
          final retryDisplay = Map<String, dynamic>.from(normalized)
            ..remove('display_in_project');
          try {
            result = await OdooSessionManager.safeCallKw({
              'model': 'project.task',
              'method': 'create',
              'args': [retryDisplay],
              'kwargs': {},
            });
            if (result != null) {
              normalized.remove('display_in_project');
            }
          } catch (_) {}
        }

        // 3. If it failed both, and it had BOTH priority (2 or 3) AND display_in_project,
        // try without display_in_project AND with capped priority.
        if (result == null &&
            normalized.containsKey('display_in_project') &&
            normalized.containsKey('priority') &&
            (normalized['priority'] == '2' || normalized['priority'] == '3')) {
          final retryBoth = Map<String, dynamic>.from(normalized)
            ..remove('display_in_project')
            ..['priority'] = '1';
          try {
            result = await OdooSessionManager.safeCallKw({
              'model': 'project.task',
              'method': 'create',
              'args': [retryBoth],
              'kwargs': {},
            });
            if (result != null) {
              normalized.remove('display_in_project');
              normalized['priority'] = '1';
            }
          } catch (_) {}
        }

        // 4. Fall back to minimal safe creation attempt
        if (result == null) {
          final minimal = <String, dynamic>{
            'name': normalized['name'],
            'project_id': normalized['project_id'],
          };
          if (normalized.containsKey('user_ids')) {
            minimal['user_ids'] = normalized['user_ids'];
          }
          if (normalized.containsKey('user_id')) {
            minimal['user_id'] = normalized['user_id'];
          }
          // Preserve the parent task link (and its display_in_project flag) so
          // the fallback doesn't silently strip the subtask relationship.
          if (normalized['parent_id'] is int) {
            minimal['parent_id'] = normalized['parent_id'];
            if (normalized.containsKey('display_in_project')) {
              minimal['display_in_project'] = normalized['display_in_project'];
            }
          }

          result = await OdooSessionManager.safeCallKw({
            'model': 'project.task',
            'method': 'create',
            'args': [minimal],
            'kwargs': {},
          });

          // If the minimal creation succeeded, try to apply the remaining fields
          // via subsequent write calls to capture as much data as possible.
          if (result != null) {
            final int newTaskId;
            if (result is int) {
              newTaskId = result;
            } else if (result is List && result.isNotEmpty) {
              newTaskId = result.first as int;
            } else {
              newTaskId = -1;
            }

            if (newTaskId != -1) {
              final remainingFields = <String, dynamic>{};
              final fieldsToSave = [
                'stage_id',
                'description',
                'date_deadline',
                'priority',
                'tag_ids'
              ];
              for (var field in fieldsToSave) {
                if (normalized.containsKey(field)) {
                  remainingFields[field] = normalized[field];
                }
              }

              if (remainingFields.isNotEmpty) {
                try {
                  await OdooSessionManager.safeCallKw({
                    'model': 'project.task',
                    'method': 'write',
                    'args': [
                      [newTaskId],
                      remainingFields,
                    ],
                    'kwargs': {},
                  });
                } catch (e) {
                  for (var entry in remainingFields.entries) {
                    try {
                      await OdooSessionManager.safeCallKw({
                        'model': 'project.task',
                        'method': 'write',
                        'args': [
                          [newTaskId],
                          {entry.key: entry.value},
                        ],
                        'kwargs': {},
                      });
                    } catch (_) {
                      // If priority write failed with '2' or '3', try capping to '1'
                      if (entry.key == 'priority' && (entry.value == '2' || entry.value == '3')) {
                        try {
                          await OdooSessionManager.safeCallKw({
                            'model': 'project.task',
                            'method': 'write',
                            'args': [
                              [newTaskId],
                              {'priority': '1'},
                            ],
                            'kwargs': {},
                          });
                        } catch (_) {}
                      }
                    }
                  }
                }
              }
            }
          }
        }
      }

      if (result != null) {
        ReviewService().trackSignificantEvent();
        if (result is int) {
          return result;
        } else if (result is List && result.isNotEmpty) {
          return result.first as int?;
        }
      }
      return null;
    } catch (e) {
      _errorMessage = mapError(e).subtitle;
      return null;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Writes [values] to task [taskId] and returns the refreshed task, or null on
  /// failure. Stage and project changes are applied optimistically and rolled back
  /// if the write fails.
  Future<TaskModel?> updateTask(int taskId, Map<String, dynamic> values) async {
    // Optimistic update for kanban grouping fields (stage_id, project_id) so the
    // card sticks in the dropped column without waiting for the server round-trip.
    // We snapshot the original task to allow rollback if the write fails.
    TaskModel? originalTask;
    bool didOptimisticUpdate = false;

    final regroups = values.containsKey('stage_id') ||
        values.containsKey('project_id');
    if (regroups) {
      final index = _tasks.indexWhere((t) => t.id == taskId);
      if (index != -1) {
        originalTask = _tasks[index];
        final newStageId = values['stage_id'];
        final newProjectId = values['project_id'];
        _tasks[index] = originalTask.copyWith(
          stageId: newStageId == null
              ? originalTask.stageId
              : (newStageId is int
                  ? newStageId
                  : int.tryParse(newStageId.toString())),
          projectId: newProjectId == null
              ? originalTask.projectId
              : (newProjectId is int
                  ? newProjectId
                  : int.tryParse(newProjectId.toString())),
        );
        didOptimisticUpdate = true;
        notifyListeners();
      }
    }

    _errorMessage = null;

    try {
      final normalized = await _normalizeValues(values);
      dynamic result;
      try {
        result = await _onTask({
          'model': 'project.task',
          'method': 'write',
          'args': [
            [taskId],
            normalized,
          ],
          'kwargs': {},
        }, taskId: taskId);
      } catch (e) {
        // Fallback strategy 1: If priority was '2' or '3', try capping to '1'
        if (normalized.containsKey('priority') &&
            (normalized['priority'] == '2' || normalized['priority'] == '3')) {
          final retryPriority = Map<String, dynamic>.from(normalized)
            ..['priority'] = '1';
          try {
            result = await _onTask({
              'model': 'project.task',
              'method': 'write',
              'args': [
                [taskId],
                retryPriority,
              ],
              'kwargs': {},
            }, taskId: taskId);
          } catch (_) {}
        }

        if (result != true) {
          try {
            result = await _onTask({
              'model': 'project.task',
              'method': 'write',
              'args': [
                [taskId],
                values,
              ],
              'kwargs': {},
            }, taskId: taskId);
          } catch (e2) {
            // Fallback strategy 2: If original values also failed and had priority '2' or '3', try capping to '1'
            if (values.containsKey('priority') &&
                (values['priority'] == '2' || values['priority'] == '3')) {
              final retryOrigPriority = Map<String, dynamic>.from(values)
                ..['priority'] = '1';
              try {
                result = await _onTask({
                  'model': 'project.task',
                  'method': 'write',
                  'args': [
                    [taskId],
                    retryOrigPriority,
                  ],
                  'kwargs': {},
                }, taskId: taskId);
              } catch (_) {}
            }
            if (result != true) {
              rethrow;
            }
          }
        }
      }

      if (result == true) {
        // Fetch the latest version from server to update local state fully
        // (including stageName/projectName/etc.).
        final updatedTask = await fetchTaskById(taskId);
        final index = _tasks.indexWhere((t) => t.id == taskId);
        if (updatedTask != null && index != -1) {
          // If we've optimistically moved the card, preserve the locally-applied
          // grouping fields. The write succeeded, so they're authoritative even
          // if a stale read replica returns the old values.
          final merged = didOptimisticUpdate
              ? updatedTask.copyWith(
                  stageId: _tasks[index].stageId,
                  projectId: _tasks[index].projectId,
                )
              : updatedTask;
          _tasks[index] = merged;
          notifyListeners();
          return merged;
        }
        // Write succeeded but follow-up read returned nothing — keep the
        // optimistic state rather than reverting.
        return updatedTask ?? (index != -1 ? _tasks[index] : null);
      }

      // Write returned a non-truthy result — roll back the optimistic update.
      if (didOptimisticUpdate && originalTask != null) {
        final index = _tasks.indexWhere((t) => t.id == taskId);
        if (index != -1) {
          _tasks[index] = originalTask;
          notifyListeners();
        }
      }
      return null;
    } catch (e) {
      _errorMessage = mapError(e).subtitle;
      // Roll back the optimistic update on error so the card returns to its
      // original column instead of remaining where the user dropped it.
      if (didOptimisticUpdate && originalTask != null) {
        final index = _tasks.indexWhere((t) => t.id == taskId);
        if (index != -1) {
          _tasks[index] = originalTask;
          notifyListeners();
        }
      }
      return null;
    }
  }

  /// Result of a deleteTask call so the UI can tell the user whether the
  /// task was removed or archived as a fallback.
  static const int taskDeleteFailed = 0;
  /// [deleteTask] result: the task was deleted.
  static const int taskDeleteUnlinked = 1;
  /// [deleteTask] result: the task could not be deleted (linked records) and was archived instead.
  static const int taskDeleteArchived = 2;

  /// Deletes a task on the server. Falls back to archiving when Odoo
  /// refuses the unlink because of linked records (typically timesheet
  /// entries, which Odoo flags via RedirectWarning). On any other failure
  /// the original task is restored and `errorMessage` carries the server's
  /// reason so the caller can show a useful message.
  ///
  /// Returns one of `taskDeleteUnlinked`, `taskDeleteArchived`, or
  /// `taskDeleteFailed`.
  Future<int> deleteTask(int taskId) async {
    final originalIndex = _tasks.indexWhere((t) => t.id == taskId);
    if (originalIndex == -1) return taskDeleteFailed;
    final originalTask = _tasks[originalIndex];

    // Optimistic removal so the list updates immediately.
    _tasks.removeAt(originalIndex);
    notifyListeners();

    try {
      // Match the working pattern used by deleteTimesheet: treat any
      // non-throwing response as success. Some Odoo servers return values
      // other than the literal `true` from unlink() (e.g. null), so a strict
      // equality check would mis-flag success as failure.
      await _onTask({
        'model': 'project.task',
        'method': 'unlink',
        'args': [
          [taskId],
        ],
        'kwargs': {},
      }, taskId: taskId);
      _errorMessage = null;
      return taskDeleteUnlinked;
    } catch (e) {

      // If Odoo blocked the delete because of linked records (timesheets,
      // subtasks, etc.), fall back to archiving — same behaviour as the
      // Odoo web UI's "you can archive it instead" hint. We use write()
      // with active=false directly because action_archive's return shape
      // varies across Odoo versions and can be misinterpreted as failure.
      if (_isBlockedByLinkedRecords(e)) {
        try {
          await _onTask({
            'model': 'project.task',
            'method': 'write',
            'args': [
              [taskId],
              {'active': false},
            ],
            'kwargs': {},
          }, taskId: taskId);
          _errorMessage = null;
          return taskDeleteArchived;
        } catch (archiveError) {
          _errorMessage = _extractOdooMessage(archiveError);
        }
      } else {
        _errorMessage = _extractOdooMessage(e);
      }

      // Restore the task on hard failure.
      if (originalIndex <= _tasks.length) {
        _tasks.insert(originalIndex, originalTask);
      } else {
        _tasks.add(originalTask);
      }
      notifyListeners();
      return taskDeleteFailed;
    }
  }

  /// True when an unlink() failure was caused by Odoo refusing to delete
  /// because of dependent records (timesheets, subtasks, …). Detected via
  /// the RedirectWarning class and the standard "you can archive it
  /// instead" / "another model requires the record" wording.
  bool _isBlockedByLinkedRecords(Object e) {
    final raw = e.toString().toLowerCase();
    return raw.contains('redirectwarning') ||
        raw.contains('another model requires the record') ||
        raw.contains('archive it instead') ||
        raw.contains('timesheet entries are weighing');
  }

  String _extractOdooMessage(Object e) {
    return mapError(e).subtitle;
  }



  /// Returns the task stages (`id`, `name`) linked to project [projectId], or an empty list on failure.
  Future<List<Map<String, dynamic>>> fetchStages(int projectId) async {
    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'project.task.type',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            [
              'project_ids',
              'in',
              [projectId],
            ],
          ],
          'fields': ['id', 'name'],
        },
      });
      return List<Map<String, dynamic>>.from(result);
    } catch (e) {
      return [];
    }
  }

  /// Creates a new project.task.type stage and links it to the given
  /// project. Returns the new stage's id on success, or null on failure
  /// (with `errorMessage` populated for the caller to surface).
  Future<int?> createTaskStage({
    required int projectId,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      _errorMessage = 'Stage name is required';
      return null;
    }

    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'project.task.type',
        'method': 'create',
        'args': [
          {
            'name': trimmed,
            // Odoo m2m write command: replace project_ids with [projectId]
            // so the new stage shows up only in this project's kanban.
            'project_ids': [
              [6, 0, [projectId]],
            ],
          }
        ],
        'kwargs': {},
      });

      if (result is int) {
        _errorMessage = null;
        return result;
      }
      if (result is List && result.isNotEmpty && result.first is int) {
        _errorMessage = null;
        return result.first as int;
      }
      _errorMessage = 'Failed to create stage';
      return null;
    } catch (e) {
      _errorMessage = mapError(e).subtitle;
      return null;
    }
  }

  /// Renames stage [stageId] to [name]. Returns whether the write succeeded.
  Future<bool> updateTaskStage(int stageId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      _errorMessage = 'Stage name is required';
      return false;
    }
    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'project.task.type',
        'method': 'write',
        'args': [
          [stageId],
          {'name': trimmed},
        ],
        'kwargs': {},
      });
      _errorMessage = null;
      return result == true;
    } catch (e) {
      _errorMessage = mapError(e).subtitle;
      return false;
    }
  }

  /// Deletes stage [stageId]. Returns whether the unlink succeeded.
  Future<bool> deleteTaskStage(int stageId) async {
    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'project.task.type',
        'method': 'unlink',
        'args': [
          [stageId],
        ],
        'kwargs': {},
      });
      _errorMessage = null;
      return result == true;
    } catch (e) {
      _errorMessage = mapError(e).subtitle;
      return false;
    }
  }

  /// Returns active internal users (`id`, `name`) for assignee pickers, or an empty list on failure.
  Future<List<Map<String, dynamic>>> fetchUsers() async {
    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'res.users',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['active', '=', true],
            ['share', '=', false],
          ],
          'fields': ['id', 'name'],
          'order': 'name ASC',
        },
      });
      return List<Map<String, dynamic>>.from(result);
    } catch (e) {
      return [];
    }
  }

  /// Returns all project tags (`id`, `name`, `color`), or an empty list on failure.
  Future<List<Map<String, dynamic>>> fetchTags() async {
    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'project.tags',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'fields': ['id', 'name', 'color'],
          'order': 'name ASC',
        },
      });
      return List<Map<String, dynamic>>.from(result);
    } catch (e) {
      return [];
    }
  }

  /// Returns the chatter messages (comments and notifications, newest first) of
  /// record [resId] on [model], or an empty list on failure.
  Future<List<Map<String, dynamic>>> fetchMessages(
    int resId, {
    String model = 'project.task',
  }) async {
    try {
      final result = await _onTask({
        'model': 'mail.message',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['res_id', '=', resId],
            ['model', '=', model],
            [
              'message_type',
              'in',
              ['comment', 'notification'],
            ],
          ],
          'fields': [
            'id',
            'author_id',
            'body',
            'date',
            'model',
            'res_id',
            'subtype_id',
            'is_internal',
          ],
          'order': 'date DESC',
        },
      }, taskId: model == 'project.task' ? resId : null);
      return List<Map<String, dynamic>>.from(result);
    } catch (e) {
      return [];
    }
  }

  /// Posts a chatter message with [body] on record [resId] of [model], as an
  /// internal note when [isInternal] is true. Returns whether it succeeded.
  Future<bool> postMessage(
    int resId,
    String body, {
    bool isInternal = false,
    String model = 'project.task',
  }) async {
    try {
      await _onTask({
        'model': model,
        'method': 'message_post',
        'args': [resId],
        'kwargs': {
          'body': body,
          'message_type': 'comment',
          'subtype_xmlid': isInternal ? 'mail.mt_note' : 'mail.mt_comment',
        },
      }, taskId: model == 'project.task' ? resId : null);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Returns the follower records (with `partner_id`) of task [taskId], or an empty list on failure.
  Future<List<Map<String, dynamic>>> fetchFollowers(int taskId) async {
    try {
      final result = await _onTask({
        'model': 'mail.followers',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['res_id', '=', taskId],
            ['res_model', '=', 'project.task'],
          ],
          'fields': ['partner_id'],
        },
      }, taskId: taskId);
      return List<Map<String, dynamic>>.from(result);
    } catch (e) {
      return [];
    }
  }

  /// Company of an already-loaded task (null if unknown).
  int? _companyOfTask(int taskId) {
    for (final t in _tasks) {
      if (t.id == taskId) return t.companyId;
    }
    for (final t in _dashboardTasks) {
      if (t.id == taskId) return t.companyId;
    }
    return null;
  }

  /// RPC on an existing task (or its attachments/followers/messages): sends
  /// all of the user's companies with the task's own company active, so a task
  /// of another company the user belongs to can still be edited instead of
  /// failing with Odoo's "multi-company issue" error.
  Future<dynamic> _onTask(Map<String, dynamic> payload, {int? taskId}) {
    return OdooSessionManager.callKwRecordScoped(
      payload,
      recordCompanyId: taskId == null ? null : _companyOfTask(taskId),
    );
  }

  /// True when [e] is Odoo's "Invalid field" error — i.e. the probed field
  /// really doesn't exist on this server (Odoo 16 has no `user_ids`). Any other
  /// failure (network, access, timeout) is not evidence about the version.
  static bool _isInvalidFieldError(Object e) =>
      e.toString().toLowerCase().contains('invalid field');

  /// Subscribes partner [partnerId] to task [taskId]. Returns whether it succeeded.
  Future<bool> addFollower(int taskId, int partnerId) async {
    try {
      // mail.followers is read-only for internal users; message_subscribe
      // is the supported way to add a follower (exists in Odoo 17–20).
      await _onTask({
        'model': 'project.task',
        'method': 'message_subscribe',
        'args': [
          [taskId],
        ],
        'kwargs': {
          'partner_ids': [partnerId],
        },
      }, taskId: taskId);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Attaches a file to task [taskId]; [base64Data] is the base64-encoded content.
  /// Returns whether the upload succeeded.
  Future<bool> uploadAttachment(
    int taskId,
    String fileName,
    String base64Data,
  ) async {
    try {
      final contentField = await OdooBinaryUtil.attachmentContentField();
      await _onTask({
        'model': 'ir.attachment',
        'method': 'create',
        'args': [
          {
            'name': fileName,
            contentField: base64Data,
            'res_model': 'project.task',
            'res_id': taskId,
          },
        ],
        'kwargs': {},
      }, taskId: taskId);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Deletes attachment [attachmentId]. Returns whether the unlink succeeded.
  Future<bool> deleteAttachment(int attachmentId) async {
    try {
      await _onTask({
        'model': 'ir.attachment',
        'method': 'unlink',
        'args': [
          [attachmentId],
        ],
        'kwargs': {},
      });
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Returns the attachments (`id`, `name`, `mimetype`) of task [taskId], or an empty list on failure.
  Future<List<Map<String, dynamic>>> fetchAttachments(int taskId) async {
    try {
      final result = await _onTask({
        'model': 'ir.attachment',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['res_model', '=', 'project.task'],
            ['res_id', '=', taskId],
          ],
          'fields': ['id', 'name', 'mimetype'],
        },
      }, taskId: taskId);
      return List<Map<String, dynamic>>.from(result);
    } catch (e) {
      return [];
    }
  }

  /// Returns `id`/`name` pairs of the open tasks in project [projectId] for task
  /// pickers (for example when logging time). Cancelled and waiting tasks are
  /// excluded where the server supports it; subtasks are named "Parent / Task".
  Future<List<Map<String, dynamic>>> fetchTasksForLookup(int projectId) async {
    // Task states that should not appear in the timesheet picker.
    // Done tasks stay visible because users sometimes log time against
    // a recently-completed task; only cancelled / waiting (on-hold)
    // tasks are hidden.
    //   `1_canceled`        — Cancelled
    //   `04_waiting_normal` — Waiting (on hold)
    const closedStates = ['1_canceled', '04_waiting_normal'];

    Future<dynamic> search(List<dynamic> domain) {
      return OdooSessionManager.safeCallKwWithoutCompany({
        'model': 'project.task',
        'method': 'search',
        'args': [domain],
        'kwargs': {'order': 'name ASC'},
      });
    }

    try {
      // Try with the state filter first. On older Odoo servers the
      // `state` field may not exist with these selection keys, in which
      // case the search throws — fall back to the unfiltered domain so
      // users still get a list (just including the closed tasks).
      dynamic ids;
      try {
        ids = await search([
          ['project_id', '=', projectId],
          ['active', '=', true],
          ['state', 'not in', closedStates],
        ]);
      } catch (e) {
        ids = await search([
          ['project_id', '=', projectId],
          ['active', '=', true],
        ]);
      }

      if (ids is List && ids.isNotEmpty) {
        final result = await OdooSessionManager.safeCallKwWithoutCompany({
          'model': 'project.task',
          'method': 'read',
          'args': [List<int>.from(ids), ['id', 'name', 'parent_id']],
          'kwargs': {},
        });

        if (result is List) {
          return result.map<Map<String, dynamic>>((t) {
            String name = t['name'] ?? '';
            final parentId = t['parent_id'];
            if (parentId is List && parentId.isNotEmpty) {
              // Format as "Parent / Task" to distinguish subtasks
              name = "${parentId[1]} / $name";
            }
            return {
              'id': t['id'],
              'name': name,
            };
          }).toList();
        }
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  void _resolveTaskUserNames(List<TaskModel> tasks) {
    for (int i = 0; i < tasks.length; i++) {
      final t = tasks[i];
      final List<String> resolvedNames = [];
      
      // 1. If multiple user_ids exist (Odoo 17+), resolve all of them
      if (t.userIds.isNotEmpty) {
        for (final uid in t.userIds) {
          final name = _userNameCache[uid];
          if (name != null) resolvedNames.add(name);
        }
      }
      
      // 2. Fallback to single userId if no names resolved yet (Odoo 16/legacy)
      if (resolvedNames.isEmpty && t.userId != null) {
        final name = _userNameCache[t.userId];
        if (name != null) resolvedNames.add(name);
      }
      
      // 3. Update the task with the joined string of names
      if (resolvedNames.isNotEmpty) {
        tasks[i] = t.copyWith(userName: resolvedNames.join(', '));
      }
    }
  }

  /// Resets all task state and caches; called when the active account changes.
  void clearTasks() {
    _knownEmptyFilters.clear();
    _tasks = [];
    _errorMessage = null;
    _error = null;
    _currentPage = 0;
    _totalCount = 0;
    selectedFilters = {};
    selectedGroupBy = null;
    selectedCreationDateGroupUnit = null;
    selectedAssignmentDateGroupUnit = null;
    selectedLastStageUpdateDateGroupUnit = null;
    selectedDeadlineDateGroupUnit = null;
    _userNameCache = {};
    tagIds = {};
    tagMap = {};
    groupExpanded = {};
    _isOfflineMode = false;
    notifyListeners();
  }

  /// Returns the base64 content of attachment [attachmentId], or null on failure.
  Future<String?> fetchAttachmentData(int attachmentId) async {
    try {
      final contentField = await OdooBinaryUtil.attachmentContentField();
      final result = await _onTask({
        'model': 'ir.attachment',
        'method': 'read',
        'args': [
          [attachmentId],
          [contentField]
        ],
        'kwargs': {},
      });
      if (result is List && result.isNotEmpty) {
        return OdooBinaryUtil.toBase64(result.first[contentField]);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Returns the current Odoo session, or null if there is none.
  Future<dynamic> getSession() async {
    return OdooSessionManager.getCurrentSession();
  }

  /// Clears the list and reloads the last quick filter; called when the app returns to the foreground.
  void refreshOnResume() {
    _tasks = [];
    _isLoading = true;
    _isOfflineMode = false;
    _errorMessage = null;
    notifyListeners();
    fetchAllTasks(forceRefresh: true, quickFilter: _lastQuickFilter ?? 'my_tasks');
  }
}
