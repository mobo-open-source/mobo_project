import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:mobo_project/core/services/odoo_session_manager.dart';
import 'package:mobo_project/core/services/connectivity_service.dart';
import 'package:mobo_project/core/services/hive_service.dart';
import 'package:mobo_project/core/utils/odoo_domain_util.dart';
import 'package:mobo_project/core/utils/odoo_version_util.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/models/app_error.dart';
import '../model/project_model.dart';
import '../model/milestone_model.dart';
import '../widgets/exctract_error.dart';

/// State holder for the project list: fetches `project.project` records from Odoo
/// (paged, searchable, filterable, groupable), caches them in Hive for offline use,
/// and exposes create/update/milestone helpers used by the project screens.
class ProjectProvider with ChangeNotifier {
  List<ProjectModel> _projects = [];
  List<Map<String, dynamic>> _projectStages = [];
  bool _isLoading = false;
  String? _errorMessage;

  /// Projects of the current page, as loaded by [fetchProjects].
  List<ProjectModel> get projects => _projects;

  /// Project stages loaded alongside the projects (and cached for offline use).
  List<Map<String, dynamic>> get projectStages => _projectStages;

  /// Whether a project fetch is currently in flight.
  bool get isLoading => _isLoading;

  // True only during a user-initiated refresh (same-tab tap / pull-to-refresh).
  // Shows the shimmer placeholder even when cached projects are already on
  // screen, without affecting silent background refreshes.
  bool _isRefreshing = false;
  bool get isRefreshing => _isRefreshing;

  // True when the last unfiltered load returned no projects: the UI then shows
  // the "no data" screen straight away instead of flashing a skeleton.
  bool _lastLoadEmpty = false;
  /// True when the last unfiltered load returned no projects and no search or
  /// filter is active, so the UI can show the empty state instead of a skeleton.
  bool get isKnownEmpty =>
      _lastLoadEmpty &&
      _error == null &&
      _searchQuery.isEmpty &&
      selectedFilters.isEmpty;

  /// Plain-text message of the last failed create/update, if any.
  String? get errorMessage => _errorMessage;
  /// Ids of the project tags currently selected in the filter sheet.
  Set<int> tagIds = {};
  /// Tag records keyed by id, used to resolve names for [tagIds].
  Map<int, Map<String, dynamic>> tagMap = {};

  // Cache for fields that are known to cause AccessErrors (e.g., stage_id in Odoo 19)
  static final Set<String> _forbiddenFields = {};
  // Set to true once we detect the running Odoo doesn't ship the
  // `is_template` field on `project.project` (older than 17). Cached for
  // the session so we don't keep retrying a domain we know will fail.
  static bool _isTemplateFieldUnsupported = false;

  // Incremented by clearProjects() on every account switch. Each fetch
  // captures the token at start; if it doesn't match when results arrive
  // the response belongs to a previous session and is discarded.
  int _fetchToken = 0;

  // Bumped ONLY by clearProjects() (account switch). Unlike _fetchToken it is
  // not touched by every fetchProjects() call, so a request that isn't a
  // project-list fetch (e.g. the dashboard's total count) isn't discarded
  // just because another screen started a project fetch meanwhile.
  int _sessionToken = 0;

  int _currentPage = 0;
  int _itemsPerPage = 40;
  int _totalCount = 0;
  int _unfilteredTotalCount = 0;

  String _searchQuery = '';
  /// Active filter flags from the filter sheet, keyed by filter name.
  Map<String, dynamic> selectedFilters = {};
  /// Field the list is currently grouped by, or null when ungrouped.
  String? selectedGroupBy;
  /// Date granularity (for example day or month) when grouping by start date.
  String? selectedStartDateGroupUnit;
  /// Date granularity (for example day or month) when grouping by end date.
  String? selectedEndDateGroupUnit;

  int get currentPage => _currentPage;

  int get itemsPerPage => _itemsPerPage;

  int get totalCount => _totalCount;

  int get unfilteredTotalCount => _unfilteredTotalCount;

  /// Number of projects currently loaded in [projects].
  int get displayedCount => _projects.length;

  /// Expanded/collapsed state of each group header in the grouped list.
  Map<String, bool> groupExpanded = {};

  AppError? _error;
  /// Structured error from the last list fetch, shown by the error/offline screens.
  AppError? get error => _error;

  // Offline support
  bool _isOfflineMode = false;
  StreamSubscription<bool>? _connectivitySub;

  /// True when the list is served from the Hive cache because there is no connectivity.
  bool get isOfflineMode => _isOfflineMode;

  /// Listens for connectivity changes and re-fetches the list when the device comes back online after being offline.
  ProjectProvider() {
    _connectivitySub = ConnectivityService.instance.onInternetChanged.listen((isOnline) {
      if (isOnline && _isOfflineMode) {
        fetchProjects(forceRefresh: true);
      }
    });
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  /// Expands or collapses the group named [groupName] in the grouped list.
  void toggleGroup(String groupName) {
    groupExpanded[groupName] = !(groupExpanded[groupName] ?? false);
    notifyListeners();
  }

  static const String _cacheKeyProjects = 'projects_all';

  Future<void> _saveProjectsToCache() async {
    try {
      final list = _projects.map((p) => p.toJson()).toList();
      HiveService.projects.put(_cacheKeyProjects, jsonEncode(list));
      if (_projectStages.isNotEmpty) {
        HiveService.projects.put('project_stages', jsonEncode(_projectStages));
      }
    } catch (_) {
      // Intentionally ignored.
    }
  }

  Future<bool> _loadProjectsFromCache() async {
    try {
      final stagesJson = HiveService.projects.get('project_stages');
      if (stagesJson != null) {
        final raw = jsonDecode(stagesJson) as List<dynamic>;
        _projectStages = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      final projectsJson = HiveService.projects.get(_cacheKeyProjects);
      if (projectsJson == null) return false;
      final list = jsonDecode(projectsJson) as List<dynamic>;
      _projects = list
          .map((e) => ProjectModel.fromJson(e as Map<String, dynamic>))
          .toList();
      _totalCount = _projects.length;
      return _projects.isNotEmpty;
    } catch (e) {
      return false;
    }
  }

  /// Loads a page of projects from Odoo, falling back to the offline cache when needed.
  ///
  /// [search], [filters] and [groupBy] update the stored query state when supplied.
  /// [forceRefresh] bypasses the in-flight guard and resets to the first page unless
  /// [page] is given, and [showShimmer] shows the skeleton even when cached data is
  /// already displayed. Responses from superseded or previous-account requests are discarded.
  Future<void> fetchProjects({
    bool forceRefresh = false,
    bool showShimmer = false,
    String? search,
    Map<String, dynamic>? filters,
    String? groupBy,
    int? page,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('userId') ?? 0;

    _error = null;

    if (_isLoading && !forceRefresh) return;

    // Bump the token so this call also supersedes any still-in-flight
    // fetchProjects call for the *same* account — not just the
    // clearProjects()/account-switch case this token originally covered.
    // Apply and Clear All both call fetchProjects(forceRefresh: true),
    // which deliberately bypasses the `_isLoading` guard above, so two
    // rapid taps (e.g. Apply then, before the response lands, Clear All)
    // used to run concurrently and whichever response happened to arrive
    // last would silently win — even if it was the *earlier* action —
    // leaving the list/badges out of sync with the filters actually
    // selected. Capturing the freshly-bumped token here (only once we've
    // committed to actually running, i.e. past the guard above) and
    // checking it before every state mutation below discards any such
    // stale response. Bumping it any earlier would let a merely-redundant
    // call that bails out on the guard above still invalidate a real,
    // still-in-flight request's token, discarding its results as if it
    // were the stale one — which is exactly what broke filtering.
    final int myToken = ++_fetchToken;

    // User-initiated refresh: surface the shimmer even over cached data.
    if (showShimmer) _isRefreshing = true;

    if (search != null) _searchQuery = search;
    if (filters != null) selectedFilters = filters;
    if (groupBy != null) selectedGroupBy = groupBy;
    // An explicit page wins over forceRefresh's reset-to-0 — nextPage()/
    // previousPage() pass both (forceRefresh to bypass the `_isLoading`
    // guard above, page to actually move), and that must land on the
    // requested page, not silently snap back to page 0.
    if (page != null) {
      _currentPage = page;
    } else if (forceRefresh) {
      _currentPage = 0;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    // ── Offline gate ────────────────────────────────────────────────────────
    final hasInternet = await ConnectivityService.instance.hasInternetAccess();
    if (myToken != _fetchToken) return;
    if (!hasInternet) {
      final loaded = await _loadProjectsFromCache();
      if (myToken != _fetchToken) return;
      _isOfflineMode = true;
      if (!loaded && _projects.isEmpty) {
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
    _isOfflineMode = false;
    // ────────────────────────────────────────────────────────────────────────

    try {
      List domain = [];

      if (_searchQuery.isNotEmpty) {
        domain.add('|');
        domain.add(['name', 'ilike', _searchQuery]);
        domain.add(['partner_id.name', 'ilike', _searchQuery]);
      }
      List filterConditions = [];
      // Templates are excluded from the default Projects view (and so from
      // the dashboard count) — they only appear when the user explicitly
      // enables the Templates filter, mirroring Odoo's standard behaviour.
      bool showTemplates = false;

      selectedFilters.forEach((filterKey, isActive) {
        if (isActive == true) {
          switch (filterKey) {
            case 'my_project':
              if (userId != 0) {
                filterConditions.add(['user_id', '=', userId]);
              }
              break;

            case 'my_favorite':
              filterConditions.add(['favorite_user_ids', 'in', [userId]]);
              break;

            case 'un_assign':
              filterConditions.add(['user_id', '=', false]);
              break;

            case 'late_milestone':
              filterConditions.add(['is_milestone_exceeded', '=', true]);
              break;

            case 'archived':
              filterConditions.add(['active', '=', false]);
              break;

            case 'templates':
              showTemplates = true;
              break;

            default:
              break;
          }
        }
      });

      // Always pin is_template explicitly so templates either appear (when
      // the filter is on) or are hidden everywhere else (list view, kanban,
      // dashboard count). Skipped silently on Odoo versions that don't have
      // this field (Odoo 16 or earlier).
      if (!_isTemplateFieldUnsupported) {
        final session = await OdooSessionManager.getCurrentSession();
        final versionUtil = OdooVersionUtil(session?.odooSession.serverVersion ?? '');
        if (versionUtil.isOdoo16 || (versionUtil.majorVersion > 0 && versionUtil.majorVersion < 17)) {
          _isTemplateFieldUnsupported = true;
        }
      }
      if (!_isTemplateFieldUnsupported) {
        domain.add(['is_template', '=', showTemplates]);
      }
      // Each checked filter is an independent, unrelated criterion (project
      // ownership, favorite status, assignment, milestone health, archived
      // state) rather than alternative values of one field — so checking
      // more of them is expected to narrow the results (AND), not broaden
      // them (OR). Odoo's domain parser ANDs consecutive top-level terms
      // implicitly, so plain concatenation is all that's needed here.
      if (filterConditions.isNotEmpty) {
        domain.addAll(filterConditions);
      }

      Future<dynamic> tryPerformFetch({required List<String> fields}) async {
        try {
          return await OdooSessionManager.safeCallKw({
            'model': 'project.project',
            'method': 'search_read',
            'args': [],
            'kwargs': {
              'fields': fields,
              'domain': domain,
              'limit': _itemsPerPage,
              'offset': _currentPage * _itemsPerPage,
              'order': 'name ASC',
            },
          });
        } catch (e) {
          final errStr = e.toString().toLowerCase();
          if (!_isTemplateFieldUnsupported && errStr.contains('is_template')) {
            _isTemplateFieldUnsupported = true;
            domain.removeWhere((item) =>
                item is List && item.isNotEmpty && item[0] == 'is_template');
            return await OdooSessionManager.safeCallKw({
              'model': 'project.project',
              'method': 'search_read',
              'args': [],
              'kwargs': {
                'fields': fields,
                'domain': domain,
                'limit': _itemsPerPage,
                'offset': _currentPage * _itemsPerPage,
                'order': 'name ASC',
              },
            });
          }
          rethrow;
        }
      }

      dynamic result;

      // Skip the first attempt if stage_id is known to be inaccessible
      final skipStageId = _forbiddenFields.contains('stage_id');

      try {
        if (!skipStageId) {
          try {
            // Attempt 1: Full Fields (Only if not forbidden)
            result = await tryPerformFetch(fields: [
              'id', 'name', 'display_name', 'date_start', 'date', 'create_date',
              'user_id', 'partner_id', 'company_id', 'task_count', 'open_task_count',
              'label_tasks', 'color', 'active', 'stage_id', 'alias_email',
              // `rating_active` (removed from project.project in 19+) is not
              // requested; the model derives it from rating_count.
              'rating_count', 'rating_avg', 'allow_milestones',
              'milestone_count', 'milestone_count_reached',
              'last_update_status', 'last_update_color', 'privacy_visibility',
              'rating_percentage_satisfaction', 'tag_ids',
            ]);
          } catch (e1) {
            String errorMsg = e1.toString().toLowerCase();
            if (errorMsg.contains('accesserror') && errorMsg.contains('stage_id')) {
              _forbiddenFields.add('stage_id');
            }
            rethrow; // Propagate to outer try-catch for fallback
          }
        } else {
          // Force fallback to Attempt 2
          throw Exception('Skipping stage_id retrieval due to previous AccessError');
        }
      } catch (eFallback) {
        // Fallback Logic
        try {
          // Attempt 2: Exclude manager/restricted fields (stage_id, privacy_visibility, alias_email, ratings, milestones)
          try {
            result = await tryPerformFetch(fields: [
              'id', 'name', 'display_name', 'date_start', 'date', 'create_date',
              'user_id', 'partner_id', 'company_id', 'task_count',
              'open_task_count', 'label_tasks', 'color', 'active', 'tag_ids',
              'last_update_status', 'last_update_color',
            ]);
          } catch (e2a) {
            rethrow;
          }
        } catch (e2) {
          try {
            // Attempt 3: Standard legacy / Community fields
            // Exclude open_task_count and last_update_status which fail on Odoo 16/Community.
            // Retain create_date, date_start, date, company_id, task_count, tags, etc.
            result = await tryPerformFetch(fields: [
              'id', 'name', 'display_name', 'date_start', 'date', 'create_date',
              'user_id', 'partner_id', 'company_id', 'task_count',
              'label_tasks', 'color', 'active', 'tag_ids',
            ]);
          } catch (e3) {
            try {
              // Attempt 4: Absolute minimum - MUST still include create_date and dates!
              result = await tryPerformFetch(fields: [
                'id', 'name', 'display_name', 'create_date', 'date_start', 'date',
                'active', 'user_id', 'partner_id', 'company_id',
              ]);
            } catch (e4) {
              rethrow;
            }
          }
        }
      }

      dynamic count;
      try {
        count = await OdooSessionManager.safeCallKw({
          'model': 'project.project',
          'method': 'search_count',
          'args': [domain],
          'kwargs': {},
        });
      } catch (eCount) {
        final errStr = eCount.toString().toLowerCase();
        if (!_isTemplateFieldUnsupported && errStr.contains('is_template')) {
          _isTemplateFieldUnsupported = true;
          domain.removeWhere((item) =>
              item is List && item.isNotEmpty && item[0] == 'is_template');
          count = await OdooSessionManager.safeCallKw({
            'model': 'project.project',
            'method': 'search_count',
            'args': [domain],
            'kwargs': {},
          });
        }
      }

      _totalCount = count is int ? count : (result is List ? result.length : 0);

      for (var project in result) {
        if (project['tag_ids'] != null) {
          tagIds.addAll(List<int>.from(project['tag_ids']));
        }
      }

      if (tagIds.isNotEmpty) {
        final tagResult = await OdooSessionManager.safeCallKw({
          'model': 'project.tags',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'domain': [
              ['id', 'in', tagIds.toList()],
            ],
            'fields': ['id', 'name', 'color'],
          },
        });
        if (tagResult is List) {
          for (var tag in tagResult) {
            tagMap[tag['id']] = tag;
          }
        }
      }

      // Fetch task counts per project separately (computed fields may not
      // be returned by search_read in all Odoo versions)
      if (result is List && result.isNotEmpty) {
        final projectIds = result.map((p) => p['id'] as int).toList();
        try {
          final taskDomain = [
            ['project_id', 'in', projectIds],
          ];
          dynamic taskCounts;
          try {
            // Odoo 19+: read_group() no longer takes `fields`; the RPC-friendly
            // grouped read is formatted_read_group() (dict per group).
            taskCounts = await OdooSessionManager.safeCallKw({
              'model': 'project.task',
              'method': 'formatted_read_group',
              'args': [taskDomain],
              'kwargs': {
                'groupby': ['project_id'],
                'aggregates': ['__count'],
              },
            });
          } catch (_) {
            // Odoo <= 18 has no formatted_read_group.
            taskCounts = await OdooSessionManager.safeCallKw({
              'model': 'project.task',
              'method': 'read_group',
              'args': [taskDomain],
              'kwargs': {
                'fields': ['project_id'],
                'groupby': ['project_id'],
              },
            });
          }
          if (taskCounts is List) {
            final countMap = <int, int>{};
            for (var group in taskCounts) {
              if (group['project_id'] is List && (group['project_id'] as List).isNotEmpty) {
                countMap[group['project_id'][0] as int] =
                    (group['__count'] ?? group['project_id_count'] ?? 0) as int;
              }
            }
            for (var json in result) {
              final pid = json['id'] as int;
              if (countMap.containsKey(pid)) {
                json['task_count'] = countMap[pid];
              }
            }
          }
        } catch (_) {
          // Intentionally ignored.
        }
      }

      // Discard results if clearProjects() was called while the network
      // request was in-flight (account switch happened mid-fetch).
      if (myToken != _fetchToken) return;

      if (result is List) {
        _projects = result.map((json) {
          List<ProjectTag> tags = [];

          if (json['tag_ids'] is List) {
            tags = (json['tag_ids'] as List)
                .where((id) => tagMap.containsKey(id))
                .map((id) => ProjectTag.fromJson(tagMap[id]!))
                .toList();
          }

          json['tags'] = tags
              .map((e) => {'id': e.id, 'name': e.name, 'color': e.color})
              .toList();

          return ProjectModel.fromOdoo(json);
        }).toList();
      } else {
        _projects = [];
      }

      // Save to Hive cache for offline access.
      await _saveProjectsToCache();

      // Fetch all available stages for projects
      try {
        final stageResult = await OdooSessionManager.safeCallKw({
          'model': 'project.project.stage',
          'method': 'search_read',
          'args': [],
          'kwargs': {
            'fields': ['id', 'name'],
            'order': 'sequence, id',
          },
        });

        if (stageResult is List) {
          _projectStages = List<Map<String, dynamic>>.from(stageResult);
        }
      } catch (e) {
        // Fallback: collect stages from projects if direct fetch fails
        final Map<int, String> collectedStages = {};
        for (var project in _projects) {
          if (project.stageId != null && project.stageName != null) {
            collectedStages[project.stageId!] = project.stageName!;
          }
        }
        _projectStages = collectedStages.entries
            .map((e) => {'id': e.key, 'name': e.value})
            .toList();
      }
    } catch (e) {
      // If Odoo doesn't know the `is_template` field (older than 17), every
      // fetch attempt above will have failed because the domain references
      // a missing field. Cache that and retry once without it so users on
      // older servers still get their projects back.
      //
      // Guard with myToken == _fetchToken: if clearProjects() was called
      // while this fetch was in-flight (account switch), do NOT set the
      // static flag — it was already reset by clearProjects and a stale
      // catch block must not flip it back to true, which would cause the
      // new session's fetchUnfilteredTotalCount to skip the template filter.
      final errStr = e.toString().toLowerCase();
      if (!_isTemplateFieldUnsupported &&
          errStr.contains('is_template') &&
          myToken == _fetchToken) {
        _isTemplateFieldUnsupported = true;
        _isLoading = false;
        await fetchProjects(
          forceRefresh: forceRefresh,
          search: search,
          filters: filters,
          groupBy: groupBy,
          page: page,
        );
        return;
      }
      _error = mapError(e);
    } finally {
      // A superseded call reaching here must not touch the loading flags —
      // the newer call that superseded it owns them and will clear them
      // itself; doing so here would prematurely flip the spinner off (or
      // notify listeners) while that newer request is still in flight.
      if (myToken == _fetchToken) {
        if (_error == null && _searchQuery.isEmpty && selectedFilters.isEmpty) {
          _lastLoadEmpty = _projects.isEmpty;
        }
        _isLoading = false;
        _isRefreshing = false;
        notifyListeners();
      }
    }
  }

  // ── Dashboard counts: same domains as Odoo's own menus ───────────────────
  //
  // The "Projects" and "All Tasks" menus filter their lists with the domain
  // stored on their window action, and that domain differs per Odoo version
  // and per installed module (e.g. hr_timesheet/helpdesk hide the internal /
  // helpdesk projects on 20 but not on 19). Hard-coding clauses therefore
  // never matched every server, so the real action domains are read from the
  // server (/web/action/load) and used as they are. Cached per session; reset
  // in clearProjects().
  final Map<String, List<dynamic>?> _actionDomains = {};

  Future<List<dynamic>?> _actionDomain(String xmlId) async {
    if (_actionDomains.containsKey(xmlId)) return _actionDomains[xmlId];
    try {
      final action = await OdooSessionManager.safeCallRPC(
        '/web/action/load',
        'call',
        {'action_id': xmlId},
      );
      if (action is Map) {
        final parsed = OdooDomainUtil.parse(action['domain']);
        // null = domain uses expressions we can't evaluate client-side
        _actionDomains[xmlId] = parsed;
        return parsed;
      }
      _actionDomains[xmlId] = null;
    } catch (e) {
      // Transient/unsupported: don't cache, the caller falls back this time.
    }
    return null;
  }

  int _openTasksCount = 0;
  bool _openTasksLoaded = false;
  int get openTasksCount => _openTasksCount;
  bool get openTasksLoaded => _openTasksLoaded;

  Set<String>? _taskFields;

  /// Number of open tasks, matching Odoo's "All Tasks" menu with its default
  /// "Open" filter (including tasks that have no project, i.e. private ones).
  Future<int> fetchOpenTasksCount() async {
    final int myToken = _sessionToken;
    try {
      final base = await _actionDomain('project.action_view_all_task');

      _taskFields ??= await () async {
        try {
          final f = await OdooSessionManager.safeCallKw({
            'model': 'project.task',
            'method': 'fields_get',
            'args': [
              ['is_closed', 'state', 'display_in_project'],
              ['type'],
            ],
            'kwargs': {},
          });
          if (f is Map) {
            return f.keys.map((k) => k.toString()).toSet();
          }
          return <String>{};
        } catch (_) {
          return <String>{};
        }
      }();

      List<dynamic> openFilter;
      if (_taskFields!.contains('is_closed')) {
        // Odoo 18+
        openFilter = [
          ['is_closed', '=', false],
        ];
      } else if (_taskFields!.contains('state')) {
        // Odoo 17
        openFilter = [
          [
            'state',
            'in',
            [
              '01_in_progress',
              '02_changes_requested',
              '03_approved',
              '04_waiting_normal',
            ],
          ],
        ];
      } else {
        // Odoo 16 and older: stages that are not folded/closed
        openFilter = [
          ['stage_id.fold', '=', false],
        ];
      }

      final hasDisplayInProject = _taskFields!.contains('display_in_project');

      final domain = [
        ...?base,
        ...openFilter,
        if (hasDisplayInProject) ['display_in_project', '=', true],
      ];

      dynamic count;
      try {
        count = await OdooSessionManager.safeCallKw({
          'model': 'project.task',
          'method': 'search_count',
          'args': [domain],
          'kwargs': {},
        });
      } catch (e) {
        // Fallback if stage_id.fold is unsupported or restricted
        count = await OdooSessionManager.safeCallKw({
          'model': 'project.task',
          'method': 'search_count',
          'args': [
            [
              ...?base,
              if (hasDisplayInProject) ['display_in_project', '=', true],
            ],
          ],
          'kwargs': {},
        });
      }

      if (myToken != _sessionToken) return _openTasksCount;
      _openTasksCount = count is int ? count : 0;
      _openTasksLoaded = true;
      notifyListeners();
      return _openTasksCount;
    } catch (e) {
      return _openTasksCount;
    }
  }

  /// Fetches the total number of non-template projects regardless of search or
  /// filters (used by the dashboard) and stores it in [unfilteredTotalCount].
  Future<int> fetchUnfilteredTotalCount() async {
    // Capture session token so stale responses from a previous account are
    // discarded (same pattern as fetchProjects).
    final int myToken = _sessionToken;

    if (!_isTemplateFieldUnsupported) {
      final session = await OdooSessionManager.getCurrentSession();
      final versionUtil = OdooVersionUtil(session?.odooSession.serverVersion ?? '');
      if (versionUtil.isOdoo16 || (versionUtil.majorVersion > 0 && versionUtil.majorVersion < 17)) {
        _isTemplateFieldUnsupported = true;
      }
    }

    // Exactly the base filter the Projects list uses in fetchProjects (no
    // templates, nothing else), so the dashboard total always equals the
    // number of projects shown on the Projects screen. (Reading Odoo's own
    // "Projects" menu domain instead hid the internal project here, giving 9
    // on the dashboard against 10 in the list.)
    Future<List<dynamic>> buildDomain() async => <dynamic>[
          if (!_isTemplateFieldUnsupported) ['is_template', '=', false],
        ];

    Future<dynamic> count(List<dynamic> domain) =>
        OdooSessionManager.safeCallKw({
          'model': 'project.project',
          'method': 'search_count',
          'args': [domain],
          'kwargs': {},
        });

    int apply(dynamic value) {
      _unfilteredTotalCount = value is int ? value : 0;
      notifyListeners();
      return _unfilteredTotalCount;
    }

    try {
      final value = await count(await buildDomain());
      // Discard if the account was switched while the request was in-flight.
      if (myToken != _sessionToken) return _unfilteredTotalCount;
      return apply(value);
    } catch (e) {
      // If the running Odoo doesn't have `is_template`, the count fails; flip
      // the flag and retry once without the template clause so older servers
      // still get a count.
      // Guard with myToken: a stale catch from the previous session must not
      // re-set the flag after clearProjects() already reset it.
      final errStr = e.toString().toLowerCase();
      if (!_isTemplateFieldUnsupported &&
          errStr.contains('is_template') &&
          myToken == _sessionToken) {
        _isTemplateFieldUnsupported = true;
        try {
          final value = await count(<dynamic>[]);
          if (myToken != _sessionToken) return _unfilteredTotalCount;
          return apply(value);
        } catch (_) {
          // fall through to error log
        }
      }
      return _unfilteredTotalCount;
    }
  }

  /// NEXT PAGE
  void nextPage() {
    if ((_currentPage + 1) * _itemsPerPage >= _totalCount) return;

    _currentPage++;
    // forceRefresh so this can't be silently dropped by the `_isLoading`
    // guard in fetchProjects — without it, a double-tap on Next while the
    // first page change is still loading would mutate _currentPage twice
    // but the second fetchProjects() call would bail out immediately,
    // leaving the displayed data on the first page while the page
    // indicator/boundary state already reflects the second.
    fetchProjects(forceRefresh: true, page: _currentPage);
  }

  /// PREVIOUS PAGE
  void previousPage() {
    if (_currentPage == 0) return;

    _currentPage--;
    fetchProjects(forceRefresh: true, page: _currentPage);
  }

  /// Resets all project state, caches and capability probes, and discards in-flight
  /// fetches; called when the active account changes.
  void clearProjects() {
    _lastLoadEmpty = false;
    // Bump the token so any in-flight fetch from the previous session
    // discards its results instead of overwriting the cleared state.
    _fetchToken++;
    _sessionToken++;

    // Reset per-server capability caches so the next account's Odoo version
    // is re-probed from scratch. Without this, a stale _isTemplateFieldUnsupported
    // = true (set on e.g. Odoo 18 without the field) would carry over to a
    // fresh account (e.g. Odoo 19 which does have the field), causing template
    // projects to appear in regular lists and inflate the dashboard count.
    _isTemplateFieldUnsupported = false;
    _actionDomains.clear();
    _taskFields = null;
    _openTasksCount = 0;
    _openTasksLoaded = false;
    _unfilteredTotalCount = 0;
    _forbiddenFields.clear();

    // Reset the loading flag so the new session's first fetch is never
    // blocked by a guard left over from an in-progress Odoo 18 fetch.
    _isLoading = false;

    _isOfflineMode = false;
    _projects = [];
    _projectStages = [];
    _errorMessage = null;
    _error = null;
    _currentPage = 0;
    _totalCount = 0;
    _unfilteredTotalCount = 0;
    _searchQuery = '';
    selectedFilters = {};
    selectedGroupBy = null;
    selectedStartDateGroupUnit = null;
    selectedEndDateGroupUnit = null;
    tagIds = {};
    tagMap = {};
    groupExpanded = {};
    notifyListeners();
  }

  /// Clears the list and reloads it from the server; called when the app returns to the foreground.
  void refreshOnResume() {
    _projects = [];
    _projectStages = [];
    _isLoading = true;
    _isOfflineMode = false;
    _errorMessage = null;
    notifyListeners();
    fetchProjects(forceRefresh: true);
  }

  /// Returns the milestones of project [projectId], or an empty list on failure.
  Future<List<MilestoneModel>> fetchMilestones(int projectId) async {
    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'project.milestone',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['project_id', '=', projectId],
          ],
          'fields': ['id', 'name', 'project_id', 'deadline', 'is_reached'],
        },
      });

      if (result is List) {
        return result.map((json) => MilestoneModel.fromOdoo(json)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  /// Marks a milestone as reached or not reached. Returns whether the write succeeded.
  Future<bool> updateMilestone(int milestoneId, bool isReached) async {
    try {
      await OdooSessionManager.safeCallKw({
        'model': 'project.milestone',
        'method': 'write',
        'args': [
          [milestoneId],
          {'is_reached': isReached},
        ],
        'kwargs': {},
      });
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Reads a project's `allow_timesheets`/`allow_billable` for the Edit
  /// Project screen. These two aren't part of the list-view field set
  /// (project_edit_screen.dart used to just default both checkboxes to
  /// true/false regardless of the project's actual settings, silently
  /// resetting them on every save) — fetched here as a separate, narrow
  /// `read` instead of adding them to fetchProjects' shared field list,
  /// since `allow_billable` isn't present on every Odoo install (e.g. no
  /// `sale` module) and a missing field there would degrade the whole
  /// project list's fallback field-fetch tier, not just this one screen.
  /// Returns null (caller falls back to defaults) if the read fails for
  /// any reason, including the field(s) not existing on this server.
  Future<Map<String, dynamic>?> fetchProjectSettings(int projectId) async {
    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'project.project',
        'method': 'read',
        'args': [
          [projectId],
          ['allow_timesheets', 'allow_billable'],
        ],
        'kwargs': {},
      });
      if (result is List && result.isNotEmpty) {
        return Map<String, dynamic>.from(result.first);
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  /// Writes [data] (Odoo field values) to project [projectId]. Stage and update-status
  /// changes are applied optimistically and rolled back if the write fails. Returns
  /// whether the write succeeded; on failure [errorMessage] is set.
  Future<bool> updateProject(int projectId, Map<String, dynamic> data) async {
    _errorMessage = null;
    // Optimistic update for kanban grouping fields (stage_id and
    // last_update_status) so a dragged card stays in the dropped column
    // while the server write is in flight. Without this the kanban
    // rebuild that follows the drag animation regroups from stale local
    // data and the card snaps back.
    ProjectModel? originalProject;
    bool didOptimisticUpdate = false;

    final regroups = data.containsKey('stage_id') ||
        data.containsKey('last_update_status');
    if (regroups) {
      final index = _projects.indexWhere((p) => p.id == projectId);
      if (index != -1) {
        originalProject = _projects[index];
        final rawStageId = data['stage_id'];
        // Odoo accepts `false` for clearing the status — model field is
        // String?, so coerce false → null locally.
        final rawStatus = data['last_update_status'];
        final newStatus = rawStatus is String ? rawStatus : null;
        _projects[index] = originalProject.copyWith(
          stageId: rawStageId is int ? rawStageId : originalProject.stageId,
          lastUpdateStatus: data.containsKey('last_update_status')
              ? newStatus
              : originalProject.lastUpdateStatus,
        );
        didOptimisticUpdate = true;
        notifyListeners();
      }
    }

    try {
      final success = await OdooSessionManager.safeCallKw({
        'model': 'project.project',
        'method': 'write',
        'args': [
          [projectId],
          data,
        ],
        'kwargs': {},
      });
      if (success == true) {
        // Skip the bulk refresh after an optimistic regroup — that
        // refresh can race the server replica and overwrite the local
        // value with the old status. Other fields are rare on the
        // kanban path, so a skipped refresh is acceptable.
        if (!didOptimisticUpdate) {
          await fetchProjects(forceRefresh: true);
        }
        return true;
      }

      _errorMessage = 'Server rejected the update';
      // Server returned not-true → roll back the optimistic update.
      if (didOptimisticUpdate && originalProject != null) {
        final i = _projects.indexWhere((p) => p.id == projectId);
        if (i != -1) {
          _projects[i] = originalProject;
          notifyListeners();
        }
      }
      return false;
    } catch (e) {
      _errorMessage = _extractProjectError(e);
      // Roll back on error so the card returns to its original column.
      if (didOptimisticUpdate && originalProject != null) {
        final i = _projects.indexWhere((p) => p.id == projectId);
        if (i != -1) {
          _projects[i] = originalProject;
          notifyListeners();
        }
      }
      return false;
    }
  }

  /// Creates a project from [data] (Odoo field values) and reloads the list.
  /// Returns whether it succeeded; on failure [errorMessage] is set.
  Future<bool> createProject(Map<String, dynamic> data) async {
    _errorMessage = null;
    try {
      final result = await _createProjectRpc(data);
      if (result != null && result is int) {
        await fetchProjects(forceRefresh: true);
        return true;
      }
      _errorMessage = 'Server returned an unexpected response';
      notifyListeners();
      return false;
    } catch (e) {
      final errStr = e.toString();
      // Some Odoo instances don't have allow_billable (e.g. no sale module).
      // Retry once without it so the project still gets created.
      if (errStr.contains('allow_billable')) {
        final retryData = Map<String, dynamic>.from(data)
          ..remove('allow_billable');
        try {
          final result = await _createProjectRpc(retryData);
          if (result != null && result is int) {
            await fetchProjects(forceRefresh: true);
            return true;
          }
        } catch (retryErr) {
          _errorMessage = _extractProjectError(retryErr);
        }
      } else {
        _errorMessage = _extractProjectError(e);
      }
      notifyListeners();
      return false;
    }
  }

  Future<dynamic> _createProjectRpc(Map<String, dynamic> data) =>
      OdooSessionManager.safeCallKw({
        'model': 'project.project',
        'method': 'create',
        'args': [data],
        'kwargs': {},
      });

  String _extractProjectError(Object e) {
    return mapError(e).subtitle;
  }

  /// Returns active users (`id`, `name`) for the project manager picker, or an empty list on failure.
  Future<List<Map<String, dynamic>>> fetchUsers() async {
    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'res.users',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['active', '=', true],
            ['id', '!=', 1],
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

  /// Returns active individual partners (`id`, `name`) for the customer picker, or an empty list on failure.
  Future<List<Map<String, dynamic>>> fetchPartners() async {
    try {
      final result = await OdooSessionManager.safeCallKw({
        'model': 'res.partner',
        'method': 'search_read',
        'args': [],
        'kwargs': {
          'domain': [
            ['active', '=', true],
            ['is_company', '=', false], // Show individuals usually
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
}
