import 'dart:async';

import 'package:flutter/material.dart';
import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:mobo_project/features/company/widgets/company_selector_widget.dart';
import 'package:mobo_project/features/profile/pages/profile_screen.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/core/routing/page_transition.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/widgets/custom_kanban_board.dart';
import 'package:mobo_project/core/widgets/premium_filter_bottom_sheet.dart';
import '../../../core/models/app_error.dart';
import '../../../core/widgets/odoo_avatar_widget.dart';
import '../model/task_model.dart';
import '../provider/task_provider.dart';
import '../widgets/task_kanban_tile.dart';
import '../widgets/task_list_tile.dart';
import 'project_task_detail_screen.dart';
import 'task_edit_screen.dart';
import 'package:mobo_project/core/widgets/mobo_capsule.dart';
import '../../../core/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_project/core/shared/widgets/app_empty_state.dart';
import 'package:mobo_project/core/shared/widgets/app_error_state.dart';
import 'package:mobo_project/core/shared/widgets/dialogs/confirm_delete_task_dialog.dart';
import 'package:mobo_project/core/shared/widgets/mobo_search_bar.dart';
import 'package:mobo_project/core/shared/widgets/filters/active_filters_badge.dart';
import 'package:mobo_project/core/shared/widgets/filters/group_by_pill.dart';
import 'package:mobo_project/core/shared/widgets/pagination/pagination_controls.dart';

/// Main "Tasks" screen: tasks across all projects with My Tasks / Sub Tasks tabs,
/// search, filters, group-by, pagination and a kanban/list toggle.
class TaskListScreen extends StatefulWidget {
  const TaskListScreen({super.key});

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> with WidgetsBindingObserver {
  // Friendly label -> technical selectedGroupBy value, shared between the
  // Group By sheet options and the GroupByPill badge (which used to show
  // the raw technical key, e.g. "creation_date", instead of a formatted
  // label like Projects'/Timesheets' pills do).
  static const Map<String, String> _groupByTechnicalNames = {
    "Assignees": "assignees",
    "Stage": "stage",
    "Project": "project",
    "Milestone": "milestone",
    "Tags": "tag",
    "Customer": "customer",
    "Company": "company",
    "Creation Date": "creation_date",
    "Assignment Date": "assign_date",
    "Last Stage Update": "last_stage",
    "Deadline": "deadline",
  };

  String? _currentFilter = 'my_tasks';
  bool _isKanbanView = true;
  String _selectedTab = 'My Tasks';
  final TextEditingController _searchController = TextEditingController();
  // Drives the landscape page-scroll. We hand-forward vertical scroll deltas
  // from the kanban's inner column ListViews to this controller so dragging
  // on the kanban also collapses the page header (chained-scroll feel).
  final ScrollController _pageScrollController = ScrollController();
  // Guard so didChangeDependencies only triggers the initial fetch once.
  bool _fetchCalled = false;
  Timer? _searchDebounce;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchDebounce?.cancel();
    _searchController.dispose();
    _pageScrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final provider = context.read<TaskProvider>();
      if (!provider.isLoading) {
        provider.fetchAllTasks(quickFilter: _currentFilter, forceRefresh: true);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_fetchCalled) return;
    _fetchCalled = true;
    
    // Wrap initial fetch requests in addPostFrameCallback to avoid the 
    // "setState() or markNeedsBuild() called during build" exception.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final tp = context.read<TaskProvider>();
        tp.fetchAllTasks(quickFilter: 'my_tasks', showShimmer: true);
        tp.loadUserNames();
        context.read<ProfileProvider>().fetchUserProfile();
        // Pre-warm cache for All Tasks and Sub Tasks so tab switches are instant.
        Future.delayed(const Duration(milliseconds: 800), () {
          if (mounted) tp.prefetchFiltersInBackground([null, 'sub_tasks']);
        });
      }
    });
  }

  void _onTabChanged(String tab) {
    setState(() {
      _selectedTab = tab;
      if (tab == 'All Tasks') {
        _currentFilter = null;
      } else if (tab == 'My Tasks') {
        _currentFilter = 'my_tasks';
      } else if (tab == 'Sub Tasks') {
        _currentFilter = 'sub_tasks';
      }
    });
    final provider = context.read<TaskProvider>();
    provider.resetPage();
    provider.fetchAllTasks(
      quickFilter: _currentFilter,
      forceRefresh: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taskProvider = context.watch<TaskProvider>();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        centerTitle: false,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        title: Text(
          'Tasks',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : Colors.black,
            fontSize: 20,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        actions: [
          CompanySelectorWidget(
            onCompanyChanged: () {
              context.read<TaskProvider>().fetchAllTasks(forceRefresh: true, quickFilter: _currentFilter);
              context.read<ProfileProvider>().fetchUserProfile(forceRefresh: true);
            },
          ),
          IconButton(
            icon: Consumer<ProfileProvider>(
              builder: (context, profile, _) {
                if (profile.userAvatar != null) {
                  return OdooAvatarWidget(
                    imageBytes: profile.userAvatar,
                    radius: 18,
                  );
                }
                return const HugeIcon(
                  icon: HugeIcons.strokeRoundedUserCircle,
                  color: ColorConstants.mainBlack,
                  size: 28,
                );
              },
            ),
            onPressed: () {
              Navigator.push(
                context,
                dynamicRoute(context, const ProfileScreen()),
              );
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'fab_task_list',
        onPressed: () async {
          final result = await Navigator.push(
            context,
            dynamicRoute(context, const TaskEditScreen()),
          );
          if (result == true) {
            if (context.mounted) {
              context.read<TaskProvider>().fetchAllTasks(
                forceRefresh: true,
                quickFilter: _currentFilter,
              );
            }
          }
        },
        backgroundColor: ColorConstants.primaryRed,
        child: const HugeIcon(icon: HugeIcons.strokeRoundedTaskAdd01, color: Colors.white, size: 28),
      ),
      body: RefreshIndicator(
            onRefresh: () async {
              final provider = context.read<TaskProvider>();
              if (provider.isOfflineMode) {
                CustomSnackbar.show(
                  context: context,
                  title: 'You\'re offline',
                  message: 'No internet connection. Showing cached data.',
                  type: SnackbarType.warning,
                );
                return;
              }
              await provider.fetchAllTasks(
                forceRefresh: true,
                quickFilter: _currentFilter,
              );
            },
            color: ColorConstants.primaryRed,
            child: OrientationBuilder(
              builder: (context, orientation) {
                final isLandscape = orientation == Orientation.landscape;
                if (isLandscape) {
                  final screenHeight = MediaQuery.of(context).size.height;
                  return SingleChildScrollView(
                    controller: _pageScrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(left: 16.0, top: 16.0, right: 16.0, bottom: 0.0),
                          child: _buildHeader(taskProvider, isDark),
                        ),
                        const SizedBox(height: 10),
                        if (_isKanbanView)
                          SizedBox(
                            height: screenHeight * 0.95,
                            child: NotificationListener<ScrollUpdateNotification>(
                              onNotification: (n) {
                                if (n.metrics.axis == Axis.vertical &&
                                    _pageScrollController.hasClients) {
                                  final delta = n.scrollDelta ?? 0.0;
                                  if (delta != 0) {
                                    final pos = _pageScrollController.position;
                                    final newOffset =
                                        (_pageScrollController.offset + delta)
                                            .clamp(0.0, pos.maxScrollExtent);
                                    if (newOffset != _pageScrollController.offset) {
                                      _pageScrollController.jumpTo(newOffset);
                                    }
                                  }
                                }
                                return false;
                              },
                              child: _buildKanbanView(taskProvider, isDark),
                            ),
                          )
                        else
                          _buildBody(taskProvider, isDark, nested: true),
                      ],
                    ),
                  );
                }
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 16.0, top: 16.0, right: 16.0, bottom: 0.0),
                      child: _buildHeader(taskProvider, isDark),
                    ),
                    const SizedBox(height: 15),
                    Expanded(
                      child: _isKanbanView
                          ? _buildKanbanView(taskProvider, isDark)
                          : _buildBody(taskProvider, isDark),
                    ),
                  ],
                );
              },
            ),
          ),
    );
  }


  List<TaskModel> _getFilteredTasks(List<TaskModel> tasks) {
    final query = _searchController.text.toLowerCase();
    if (query.isEmpty) return tasks;
    return tasks.where((task) {
      return task.name.toLowerCase().contains(query) ||
          (task.projectName?.toLowerCase().contains(query) ?? false) ||
          (task.userName?.toLowerCase().contains(query) ?? false);
    }).toList();
  }

  Widget _buildViewSelector(bool isDark) {
    final items = [
      {'icon': Icons.view_kanban_rounded, 'label': 'Kanban'},
      {'icon': Icons.view_list, 'label': 'List'},
    ];

    return DropdownButtonHideUnderline(
      child: DropdownButton2<int>(
        iconStyleData: IconStyleData(
        icon: HugeIcon(icon: HugeIcons.strokeRoundedArrowDown01, size: 18, color: isDark ? Colors.grey[400]! : Colors.grey[600]!),
        iconSize: 18,
      ),
        isExpanded: true,
        value: _isKanbanView ? 0 : 1,
        items: items.asMap().entries.map((entry) {
          final icon = entry.value['icon'];
          return DropdownMenuItem<int>(
            value: entry.key,
            child: Row(
              children: [
                icon is IconData
                    ? Icon(
                        icon,
                        size: 18,
                        color: isDark ? Colors.grey[400]! : Colors.grey[700]!,
                      )
                    : HugeIcon(
                        icon: icon as List<List<dynamic>>,
                        size: 18,
                        color: isDark ? Colors.grey[400]! : Colors.grey[700]!,
                      ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.value['label'] as String,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
        menuItemStyleData: MoboDropdownMenu.compactItemStyle,
        selectedItemBuilder: (context) {
          return items.map((item) {
            final icon = item['icon'];
            return Row(
              children: [
                icon is IconData
                    ? Icon(
                        icon,
                        size: 18,
                        color: isDark ? Colors.grey[400]! : Colors.grey[700]!,
                      )
                    : HugeIcon(
                        icon: icon as List<List<dynamic>>,
                        size: 18,
                        color: isDark ? Colors.grey[400]! : Colors.grey[700]!,
                      ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item['label'] as String,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
              ],
            );
          }).toList();
        },
        onChanged: (index) {
          if (index != null) {
            setState(() {
              _isKanbanView = index == 0;
            });
          }
        },
        buttonStyleData: ButtonStyleData(
          height: 36,
          width: 104,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
              width: 1,
            ),
            color: isDark ? Colors.grey[900] : Colors.grey[100],
          ),
        ),
        dropdownStyleData: DropdownStyleData(
          maxHeight: 250,
          width: 140,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: isDark ? Colors.grey[900] : Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _buildPaginationControls(bool isDark, TaskProvider provider) {
    if (provider.totalCount <= provider.itemsPerPage) return const SizedBox.shrink();
    final canPrev = provider.currentPage > 0;
    final canNext =
        (provider.currentPage + 1) * provider.itemsPerPage < provider.totalCount;
    return PaginationControls(
      isDark: isDark,
      canGoToPreviousPage: canPrev,
      canGoToNextPage: canNext,
      onPreviousPage: () => provider.previousPage(filter: _currentFilter),
      onNextPage: () => provider.nextPage(filter: _currentFilter),
      paginationText:
          '${_getPageRange(provider.currentPage, provider.itemsPerPage, provider.totalCount)} / ${provider.totalCount}',
    );
  }

  Widget _buildActiveFiltersOrTitle(bool isDark, TaskProvider provider) {
    final hasFilters = provider.selectedFilters.isNotEmpty;
    final hasGroupBy = (provider.selectedGroupBy?.isNotEmpty ?? false);

    if (!hasFilters && !hasGroupBy) {
      return Text(
        _selectedTab,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : Colors.black87,
        ),
      );
    }

    // Show the friendly label ("Creation Date") the pill was picked from,
    // not the raw technical value ("creation_date") stored in the provider.
    String? groupByLabel;
    if (hasGroupBy) {
      groupByLabel = _groupByTechnicalNames.entries
          .firstWhere(
            (entry) => entry.value == provider.selectedGroupBy,
            orElse: () => MapEntry(provider.selectedGroupBy!, ''),
          )
          .key;
    }

    // Scrollable rather than a bare Row: this competes for horizontal space
    // with the view-selector dropdown and pagination controls in the same
    // header row, and a fixed-size Row can't shrink itself to fit — it
    // would overflow instead once both badges are showing on a narrower
    // screen (or a longer group-by label).
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasFilters)
            ActiveFiltersBadge(
              count: provider.selectedFilters.length,
              isDark: isDark,
            ),
          if (hasGroupBy) ...[
            if (hasFilters) const SizedBox(width: 8),
            GroupByPill(label: groupByLabel ?? "Group", isDark: isDark),
          ],
        ],
      ),
    );
  }

  Widget _buildHeader(TaskProvider provider, bool isDark) {
    return Column(
      children: [
        MoboSearchBar(
          controller: _searchController,
          hintText: 'Search by task name or project',
          hasActiveFilter: provider.selectedFilters.isNotEmpty,
          onFilterTap: () {
            FocusScope.of(context).unfocus();
            _openFilterGroupBySheet(provider, context);
          },
          onChanged: (value) {
            setState(() {});
            // Wait for typing to actually pause instead of hitting the
            // server on every keystroke. Previously this only reset the
            // page and rebuilt — the actual search was never sent to the
            // server, so it only ever matched whatever ~40 tasks were
            // already loaded on the current page instead of the full
            // dataset.
            _searchDebounce?.cancel();
            _searchDebounce = Timer(const Duration(milliseconds: 500), () {
              final provider = context.read<TaskProvider>();
              provider.resetPage();
              provider.fetchAllTasks(
                quickFilter: _currentFilter,
                search: value,
                forceRefresh: true,
                showShimmer: true,
              );
            });
          },
        ),
        const SizedBox(height: 10),
        // Secondary header: filters/title + view selector + pagination
        _isKanbanView
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                        child: _buildActiveFiltersOrTitle(isDark, provider)),
                    SizedBox(width: 104, child: _buildViewSelector(isDark)),
                  ],
                ),
              )
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                        child: _buildActiveFiltersOrTitle(isDark, provider)),
                    const SizedBox(width: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(width: 104, child: _buildViewSelector(isDark)),
                        const SizedBox(width: 8),
                        _buildPaginationControls(isDark, provider),
                      ],
                    ),
                  ],
                ),
              ),
        const SizedBox(height: 10),
        // Tab bar: My Tasks / All Tasks / Sub Tasks
        Builder(
          builder: (context) {
            final isAdmin = context.watch<ProfileProvider>().isProjectManager;
            return Row(
              children: [
                Expanded(child: _buildTab('My Tasks')),
                if (isAdmin) ...[
                  const SizedBox(width: 6),
                  Expanded(child: _buildTab('All Tasks')),
                ],
                const SizedBox(width: 6),
                Expanded(child: _buildTab('Sub Tasks')),
              ],
            );
          },
        ),
      ],
    );
  }

  String _getPageRange(int page, int perPage, int total) {
    if (total == 0) return "0";

    final start = page * perPage + 1;
    int end = start + perPage - 1;

    if (end > total) end = total;

    return "$start-$end";
  }

  void _openFilterGroupBySheet(TaskProvider provider, BuildContext context) {
    final List<FilterGroup> filterGroups = [
      FilterGroup(
        title: "Filters",
        options: [
          FilterOption(
            title: "My Task",
            value: provider.selectedFilters['my_task'] == true,
          ),
          FilterOption(
            title: "Followed",
            value: provider.selectedFilters['followed'] == true,
          ),
          FilterOption(
            title: "Unassigned",
            value: provider.selectedFilters['un_assign'] == true,
          ),
          FilterOption(
            title: "Private Tasks",
            value: provider.selectedFilters['private_task'] == true,
          ),
          FilterOption(
            title: "Open Tasks",
            value: provider.selectedFilters['open_task'] == true,
          ),
          FilterOption(
            title: "Closed Tasks",
            value: provider.selectedFilters['close_task'] == true,
          ),
          FilterOption(
            title: "Archived",
            value: provider.selectedFilters['archived'] == true,
          ),
        ],
      ),
    ];

    final Map<String, String> groupTechnicalNames = _groupByTechnicalNames;

    final Map<String, String> groupSubtitles = {
      "Assignees": "Group by assigned team member",
      "Stage": "Group by task stage",
      "Project": "Group by associated project",
      "Milestone": "Group by project milestone",
      "Tags": "Group by task tags",
      "Customer": "Group by customer name",
      "Company": "Group by company",
      "Creation Date": "Group by task creation date",
      "Assignment Date": "Group by date assigned",
      "Last Stage Update": "Group by last stage change date",
      "Deadline": "Group by task deadline",
    };

    final List<FilterGroup> groupByOptions = [
      FilterGroup(
        title: "Group By",
        options: groupTechnicalNames.keys.map((label) {
          final tech = groupTechnicalNames[label]!;
          final isSelected = provider.selectedGroupBy == tech;
          String? dateUnit;
          if (isSelected) {
            switch (tech) {
              case 'creation_date':
                dateUnit = provider.selectedCreationDateGroupUnit;
                break;
              case 'assign_date':
                dateUnit = provider.selectedAssignmentDateGroupUnit;
                break;
              case 'last_stage':
                dateUnit = provider.selectedLastStageUpdateDateGroupUnit;
                break;
              case 'deadline':
                dateUnit = provider.selectedDeadlineDateGroupUnit;
                break;
            }
          }
          return FilterOption(
            title: label,
            subtitle: groupSubtitles[label],
            value: isSelected,
            selectedValue: dateUnit,
          );
        }).toList(),
      ),
    ];

    PremiumFilterBottomSheet.show(
      context: context,
      title: 'Filter & Group By',
      filterGroups: filterGroups,
      groupByOptions: groupByOptions,
      onApply: (values) {
        final Map<String, bool> rawFilters = {
          "my_task": values['filters_my_task'] ?? false,
          "followed": values['filters_followed'] ?? false,
          "un_assign": values['filters_unassigned'] ?? false,
          "private_task": values['filters_private_tasks'] ?? false,
          "open_task": values['filters_open_tasks'] ?? false,
          "close_task": values['filters_closed_tasks'] ?? false,
          "archived": values['filters_archived'] ?? false,
        };
        final Map<String, dynamic> newFilters = {};
        rawFilters.forEach((key, value) {
          if (value) newFilters[key] = true;
        });

        String? newGroupBy;
        String? newCreationDateUnit;
        String? newAssignmentDateUnit;
        String? newLastStageUpdateDateUnit;
        String? newDeadlineDateUnit;

        groupTechnicalNames.forEach((label, tech) {
          final key = 'group_by_${label.toLowerCase().replaceAll(' ', '_')}';
          if (values[key] == true) {
            newGroupBy = tech;
            final unit = values['${key}_value'];
            switch (tech) {
              case 'creation_date':
                newCreationDateUnit = unit;
                break;
              case 'assign_date':
                newAssignmentDateUnit = unit;
                break;
              case 'last_stage':
                newLastStageUpdateDateUnit = unit;
                break;
              case 'deadline':
                newDeadlineDateUnit = unit;
                break;
            }
          }
        });

        provider.selectedGroupBy = newGroupBy;
        provider.selectedCreationDateGroupUnit = newCreationDateUnit;
        provider.selectedAssignmentDateGroupUnit = newAssignmentDateUnit;
        provider.selectedLastStageUpdateDateGroupUnit =
            newLastStageUpdateDateUnit;
        provider.selectedDeadlineDateGroupUnit = newDeadlineDateUnit;

        provider.resetPage();
        provider.fetchAllTasks(
          forceRefresh: true,
          quickFilter: _currentFilter,
          filters: newFilters,
        );
      },
    );
  }

  Widget _buildTab(String label) {
    return MoboCapsule(
      label: label,
      isSelected: _selectedTab == label,
      onTap: () => _onTabChanged(label),
    );
  }

  KanbanGroupConfig buildProjectGrouping(List<TaskModel> tasks) {
    final projects = <int, String>{};
    bool hasPrivateTasks = false;

    for (var t in tasks) {
      if (t.projectId != null) {
        projects[t.projectId!] = t.projectName ?? "No Project";
      } else {
        hasPrivateTasks = true;
      }
    }

    final List<Map<String, dynamic>> stages = projects.entries
        .map<Map<String, dynamic>>((e) => {"id": e.key, "name": e.value})
        .toList();

    // Add a "Private Tasks" column for tasks with no project (project_id = false)
    if (hasPrivateTasks) {
      stages.add(<String, dynamic>{"id": 0, "name": "Private Tasks"});
    }

    return KanbanGroupConfig(
      stages: stages,
      getStageId: (t) => t.projectId ?? 0,
      getStageName: (t) => t.projectId != null
          ? (t.projectName ?? "No Project")
          : "Private Tasks",
    );
  }

  KanbanGroupConfig buildAssigneeGrouping(
    List<TaskModel> tasks,
    TaskProvider provider,
  ) {
    final grouped = <int, String>{};

    for (var t in tasks) {
      final ids = t.userIds.isNotEmpty
          ? t.userIds
          : (t.userId != null ? [t.userId!] : [0]);

      final id = ids.first;
      grouped[id] =
          provider.userNameCache[id] ?? (id == 0 ? "Unassigned" : "User $id");
    }

    return KanbanGroupConfig(
      stages: grouped.entries
          .map((e) => {"id": e.key, "name": e.value})
          .toList(),
      getStageId: (t) {
        final ids = t.userIds.isNotEmpty
            ? t.userIds
            : (t.userId != null ? [t.userId!] : [0]);
        return ids.first;
      },
      getStageName: (t) {
        final ids = t.userIds.isNotEmpty
            ? t.userIds
            : (t.userId != null ? [t.userId!] : []);

        if (ids.isEmpty) return "Unassigned";

        return provider.userNameCache[ids.first] ??
            (ids.length == 1 ? "User ${ids.first}" : "${ids.length} assignees");
      },
    );
  }

  KanbanGroupConfig buildStageGrouping(List<TaskModel> tasks) {
    final stagesMap = <int, String>{};

    for (var t in tasks) {
      if (t.stageId != null) {
        stagesMap[t.stageId!] = t.stageName ?? "No Stage";
      }
    }

    final hasUnstaged = tasks.any((t) => t.stageId == null);
    final List<Map<String, dynamic>> stages = stagesMap.entries
        .map((e) => <String, dynamic>{"id": e.key, "name": e.value})
        .toList();
    if (hasUnstaged || stages.isEmpty) {
      stages.add({"id": 0, "name": "No Stage"});
    }

    return KanbanGroupConfig(
      stages: stages,
      getStageId: (t) => t.stageId ?? 0,
      getStageName: (t) => t.stageName ?? "No Stage",
    );
  }

  KanbanGroupConfig buildTagGrouping(List<TaskModel> tasks) {
    final tags = <int, String>{};

    for (var t in tasks) {
      for (var tag in t.tags) {
        tags[tag.id] = tag.name;
      }
    }

    final hasUntagged = tasks.any((t) => t.tags.isEmpty);
    final List<Map<String, dynamic>> stages = tags.entries
        .map((e) => <String, dynamic>{"id": e.key, "name": e.value})
        .toList();
    if (hasUntagged || stages.isEmpty) {
      stages.add({"id": 0, "name": "No Tag"});
    }

    return KanbanGroupConfig(
      stages: stages,
      getStageId: (t) => t.tags.isNotEmpty ? t.tags.first.id : 0,
      getStageName: (t) => t.tags.isNotEmpty ? t.tags.first.name : "No Tag",
    );
  }

  KanbanGroupConfig buildMilestoneGrouping(List<TaskModel> tasks) {
    final milestones = <int, String>{};

    for (var t in tasks) {
      if (t.milestoneId != null) {
        milestones[t.milestoneId!] = t.milestoneName ?? "No Milestone";
      }
    }

    final hasNone = tasks.any((t) => t.milestoneId == null);
    final List<Map<String, dynamic>> stages = milestones.entries
        .map((e) => <String, dynamic>{"id": e.key, "name": e.value})
        .toList();
    if (hasNone || stages.isEmpty) {
      stages.add({"id": 0, "name": "No Milestone"});
    }

    return KanbanGroupConfig(
      stages: stages,
      getStageId: (t) => t.milestoneId ?? 0,
      getStageName: (t) => t.milestoneName ?? "No Milestone",
    );
  }

  KanbanGroupConfig buildCustomerGrouping(List<TaskModel> tasks) {
    final customers = <int, String>{};

    for (var t in tasks) {
      if (t.customerId != null) {
        customers[t.customerId!] = t.customerName ?? "No Customer";
      }
    }

    final hasNone = tasks.any((t) => t.customerId == null);
    final List<Map<String, dynamic>> stages = customers.entries
        .map((e) => <String, dynamic>{"id": e.key, "name": e.value})
        .toList();
    if (hasNone || stages.isEmpty) {
      stages.add({"id": 0, "name": "No Customer"});
    }

    return KanbanGroupConfig(
      stages: stages,
      getStageId: (t) => t.customerId ?? 0,
      getStageName: (t) => t.customerName ?? "No Customer",
    );
  }

  KanbanGroupConfig buildCompanyGrouping(List<TaskModel> tasks) {
    final companies = <int, String>{};

    for (var t in tasks) {
      if (t.companyId != null) {
        companies[t.companyId!] = t.companyName ?? "No Company";
      }
    }

    final hasNone = tasks.any((t) => t.companyId == null);
    final List<Map<String, dynamic>> stages = companies.entries
        .map((e) => <String, dynamic>{"id": e.key, "name": e.value})
        .toList();
    if (hasNone || stages.isEmpty) {
      stages.add({"id": 0, "name": "No Company"});
    }

    return KanbanGroupConfig(
      stages: stages,
      getStageId: (t) => t.companyId ?? 0,
      getStageName: (t) => t.companyName ?? "No Company",
    );
  }

  String _dateGroupKey(DateTime date, String unit) {
    switch (unit) {
      case "year":
        return "${date.year}";
      case "quarter":
        return "Q${((date.month - 1) ~/ 3) + 1} ${date.year}";
      case "month":
        return "${date.year}-${date.month}";
      case "week":
        return "Week ${((date.day - 1) ~/ 7) + 1} ${date.month}";
      default:
        return date.toIso8601String().split("T")[0];
    }
  }

  KanbanGroupConfig buildDateGrouping(
    List<TaskModel> tasks,
    DateTime? Function(TaskModel) getDate,
    String unit,
  ) {
    final groups = <String, List<TaskModel>>{};

    for (var t in tasks) {
      final date = getDate(t);
      if (date == null) continue;
      groups.putIfAbsent(_dateGroupKey(date, unit), () => []).add(t);
    }

    final hasNoDate = tasks.any((t) => getDate(t) == null);
    final List<Map<String, dynamic>> stages = groups.keys
        .map((e) => <String, dynamic>{"id": e.hashCode, "name": e})
        .toList();
    if (hasNoDate || stages.isEmpty) {
      stages.add({"id": 0, "name": "No Date"});
    }

    return KanbanGroupConfig(
      stages: stages,
      getStageId: (t) {
        final date = getDate(t);
        if (date == null) return 0;
        return _dateGroupKey(date, unit).hashCode;
      },
      getStageName: (t) {
        final date = getDate(t);
        if (date == null) return "No Date";
        return _dateGroupKey(date, unit);
      },
    );
  }

  Widget _buildKanbanView(TaskProvider provider, bool isDark) {
    // This tab was empty last time: go straight to the "no data" screen (it
    // re-checks in the background) instead of flashing a skeleton first.
    if (provider.isKnownEmpty(_currentFilter)) {
      return _buildEmptyState(provider, isDark, showClearFilters: false);
    }

    if (provider.isLoading ||
        provider.isRefreshing ||
        provider.tasksForFilter != _currentFilter) {
      return _buildKanbanShimmer(isDark);
    }

    if (provider.error != null) {
      return _buildErrorState(provider, isDark, provider.error!);
    }

    final filteredTasks = _getFilteredTasks(provider.tasks);
    final hasFilters = provider.selectedFilters.isNotEmpty;
    final hasGroupBy = provider.selectedGroupBy?.isNotEmpty ?? false;

    if (filteredTasks.isEmpty) {
      return _buildEmptyState(
        provider,
        isDark,
        showClearFilters: hasFilters || hasGroupBy,
      );
    }

    final groupBy = provider.selectedGroupBy;

    late KanbanGroupConfig config;

    switch (groupBy) {
      case "assignees":
        config = buildAssigneeGrouping(filteredTasks, provider);
        break;

      case "stage":
        config = buildStageGrouping(filteredTasks);
        break;

      case "tag":
        config = buildTagGrouping(filteredTasks);
        break;

      case "milestone":
        config = buildMilestoneGrouping(filteredTasks);
        break;

      case "customer":
        config = buildCustomerGrouping(filteredTasks);
        break;

      case "company":
        config = buildCompanyGrouping(filteredTasks);
        break;

      case "creation_date":
        config = buildDateGrouping(
          filteredTasks,
          (t) => t.createDate,
          provider.selectedCreationDateGroupUnit ?? "month",
        );
        break;

      case "assign_date":
        config = buildDateGrouping(
          filteredTasks,
          (t) => t.dateAssign,
          provider.selectedAssignmentDateGroupUnit ?? "month",
        );
        break;

      case "last_stage":
        config = buildDateGrouping(
          filteredTasks,
          (t) => t.dateLastStageUpdate,
          provider.selectedLastStageUpdateDateGroupUnit ?? "month",
        );
        break;

      case "deadline":
        config = buildDateGrouping(
          filteredTasks,
          (t) => t.dateDeadline,
          provider.selectedDeadlineDateGroupUnit ?? "month",
        );
        break;

      case "project":
      case null:
      default:
        config = buildProjectGrouping(filteredTasks);
    }
    return CustomKanbanBoard<TaskModel>(
      key: ValueKey('kanban_${provider.selectedGroupBy}_${provider.selectedFilters.hashCode}_${provider.tasks.length}'),
      data: filteredTasks,
      stages: config.stages,
      getStageId: config.getStageId,
      getStageName: config.getStageName,
      onAddPressed: (stageId) => _addNewTask(stageId),
      itemBuilder: (task) => TaskKanbanTile(
        task: task,
        isAdmin: context.read<ProfileProvider>().isProjectManager,
        onDelete: () => _confirmAndDeleteTask(task),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ProjectTaskDetailScreen(task: task),
            ),
          ).then((_) {
            if (context.mounted) {
              context.read<TaskProvider>().fetchAllTasks(
                forceRefresh: true,
                quickFilter: _currentFilter,
              );
            }
          });
        },
      ),
      onReorder: (task, newGroupId, newGroupName) {
        // The kanban can be grouped by several different fields. Each
        // grouping decides which Odoo field actually changes when a card
        // is dropped into another column. Hard-coding `project_id` was the
        // original bug: dropping a card while grouped by *stage* sent a
        // stage id into the project_id field, the server rejected the
        // write, the optimistic move rolled back, and the card "snapped".
        final group = provider.selectedGroupBy;
        Map<String, dynamic>? values;
        switch (group) {
          case 'stage':
            if (task.stageId == newGroupId) return;
            values = {'stage_id': newGroupId};
            break;
          case 'assignees':
            // Assignees is a many2many. Replace the assignees with just
            // the dropped column's user so the card moves cleanly.
            if (newGroupId == 0) {
              // "No Assignee" column — clear all assignees.
              values = {
                'user_ids': [
                  [6, 0, <int>[]],
                ],
              };
            } else {
              values = {
                'user_ids': [
                  [6, 0, [newGroupId]],
                ],
              };
            }
            break;
          case 'project':
          case null:
            if (task.projectId == newGroupId) return;
            values = {'project_id': newGroupId};
            break;
          default:
            // tag / milestone / customer / company / date groupings:
            // moving a card between these columns has no single field to
            // write, so we just no-op rather than corrupt the record.
            return;
        }

        // The provider applies an optimistic local update and rolls back on
        // failure, so we only refetch when the write fails — otherwise the
        // bulk refresh can race the server replica and snap the card back.
        context
            .read<TaskProvider>()
            .updateTask(task.id, values)
            .then((updatedTask) {
              if (context.mounted) {
                if (updatedTask == null) {
                  final provider = context.read<TaskProvider>();
                  final error = provider.errorMessage ?? 'Access Denied: You do not have permission to edit this task.';
                  final isAccessError = error.toLowerCase().contains('access');
                  CustomSnackbar.showError(context, isAccessError ? 'Access Error: You cannot move this task.' : error);
                  provider.fetchAllTasks(
                    forceRefresh: true,
                    quickFilter: _currentFilter,
                  );
                }
              }
            });
      },
      onRefresh: () => provider.fetchAllTasks(
        forceRefresh: true,
        quickFilter: _currentFilter,
      ),
      isLoading: provider.isLoading,
    );
  }

  void _addNewTask(int stageId) async {
    final provider = context.read<TaskProvider>();
    final groupBy = provider.selectedGroupBy;

    int? projectId;
    int? initialStageId;

    if (stageId != 0) {
      if (groupBy == 'project' || groupBy == null) {
        projectId = stageId;
      } else if (groupBy == 'stage') {
        initialStageId = stageId;
      }
    }

    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TaskEditScreen(
          initialProjectId: projectId,
          initialStageId: initialStageId,
        ),
      ),
    );
    if (result == true && mounted) {
      context.read<TaskProvider>().fetchAllTasks(
            forceRefresh: true,
            quickFilter: _currentFilter,
          );
    }
  }

  Map<String, List<TaskModel>> _groupTasks(
    List<TaskModel> tasks,
    TaskProvider provider,
  ) {
    final groupBy = provider.selectedGroupBy;

    String Function(TaskModel) getKey;

    switch (groupBy) {
      case "project":
        getKey = (t) => t.projectName ?? "No Project";
        break;

      case "stage":
        getKey = (t) => t.stageName ?? "No Stage";
        break;

      case "assignees":
        getKey = (t) => t.userName ?? "Unassigned";
        break;

      case "tag":
        getKey = (t) => t.tags.isNotEmpty ? t.tags.first.name : "No Tag";
        break;

      case "milestone":
        getKey = (t) => t.milestoneName ?? "No Milestone";
        break;

      case "customer":
        getKey = (t) => t.customerName ?? "No Customer";
        break;

      case "company":
        getKey = (t) => t.companyName ?? "No Company";
        break;

      case "creation_date":
        getKey = (t) => t.createDate != null
            ? "${t.createDate!.year}-${t.createDate!.month}"
            : "No Date";
        break;

      case "assign_date":
        getKey = (t) => t.dateAssign != null
            ? "${t.dateAssign!.year}-${t.dateAssign!.month}"
            : "No Date";
        break;

      case "last_stage":
        getKey = (t) => t.dateLastStageUpdate != null
            ? "${t.dateLastStageUpdate!.year}-${t.dateLastStageUpdate!.month}"
            : "No Date";
        break;

      case "deadline":
        getKey = (t) => t.dateDeadline != null
            ? "${t.dateDeadline!.year}-${t.dateDeadline!.month}"
            : "No Deadline";
        break;

      default:
        getKey = (t) => "All Tasks";
    }

    final Map<String, List<TaskModel>> grouped = {};

    for (var t in tasks) {
      final key = getKey(t);
      grouped.putIfAbsent(key, () => []).add(t);
    }

    return grouped;
  }

  Widget _buildEmptyState(
    TaskProvider provider,
    bool isDark, {
    bool showClearFilters = false,
  }) {
    return AppEmptyState(
      title: 'No Tasks found',
      subtitle: showClearFilters ? 'Try adjusting your filter' : '',
      onAction: showClearFilters
          ? () {
              // Scope matches the filter sheet's own "Clear All" and the
              // Projects screen's empty-state button — filters and
              // group-by only, leaving a typed search term in place.
              provider.selectedFilters.clear();
              provider.selectedGroupBy = null;
              provider.selectedCreationDateGroupUnit = null;
              provider.selectedAssignmentDateGroupUnit = null;
              provider.selectedLastStageUpdateDateGroupUnit = null;
              provider.selectedDeadlineDateGroupUnit = null;
              provider.resetPage();
              provider.fetchAllTasks(
                forceRefresh: true,
                quickFilter: _currentFilter,
              );
              setState(() {});
            }
          : null,
    );
  }

  Widget _buildErrorState(TaskProvider provider, bool isDark, AppError error) {
    return AppErrorState(
      title: error.title,
      subtitle: error.subtitle,
      onRetry: () => provider.fetchAllTasks(forceRefresh: true),
    );
  }

  Widget _buildBody(TaskProvider provider, bool isDark, {bool nested = false}) {
    // Known-empty tab: show the "no data" screen, not a skeleton (see
    // _buildKanbanView).
    if (provider.isKnownEmpty(_currentFilter)) {
      return _buildEmptyState(provider, isDark, showClearFilters: false);
    }

    if (provider.isLoading ||
        provider.isRefreshing ||
        provider.tasksForFilter != _currentFilter) {
      return _buildShimmer(isDark, nested: nested);
    }

    if (provider.error != null) {
      return _buildErrorState(provider, isDark, provider.error!);
    }

    final filteredTasks = _getFilteredTasks(provider.tasks);
    final hasFilters = provider.selectedFilters.isNotEmpty;
    final hasGroupBy = provider.selectedGroupBy?.isNotEmpty ?? false;

    if (filteredTasks.isEmpty) {
      return _buildEmptyState(
        provider,
        isDark,
        showClearFilters: hasFilters || hasGroupBy,
      );
    }

    if (provider.selectedGroupBy != null &&
        provider.selectedGroupBy!.isNotEmpty) {
      final grouped = _groupTasks(filteredTasks, provider);
      final groupKeys = grouped.keys.toList();

      return ListView.builder(
        shrinkWrap: nested,
        physics: nested ? const NeverScrollableScrollPhysics() : const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(left: 16, right: 16, top: 8, bottom: 16),
        itemCount: groupKeys.length,
        itemBuilder: (context, index) {
          final groupName = groupKeys[index];
          final groupTasks = grouped[groupName]!;

          final isExpanded = provider.groupExpanded[groupName] ?? false;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[900] : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? Colors.white.withOpacity(0.08)
                    : Colors.black.withOpacity(0.06),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                InkWell(
                  splashColor: Colors.transparent,
                  highlightColor: Colors.transparent,
                  onTap: () => provider.toggleGroup(groupName),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                groupName,
                                style: TextStyle(
                                  color: isDark ? Colors.white : Colors.black,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${groupTasks.length} task${groupTasks.length != 1 ? 's' : ''}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                        ),
                        HugeIcon(
                          icon: isExpanded
                              ? HugeIcons.strokeRoundedArrowUp01
                              : HugeIcons.strokeRoundedArrowDown01,
                          color: isDark ? Colors.white70 : Colors.black87,
                          size: 24,
                        ),
                      ],
                    ),
                  ),
                ),

                if (isExpanded)
                  ...groupTasks.map(
                    (task) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                      child: TaskListTile(
                        task: task,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  ProjectTaskDetailScreen(task: task),
                            ),
                          ).then((_) {
                            if (context.mounted) {
                              context.read<TaskProvider>().fetchAllTasks(
                                forceRefresh: true,
                                quickFilter: _currentFilter,
                              );
                            }
                          });
                        },
                        isAdmin: context.read<ProfileProvider>().isProjectManager,
                        onDelete: () => _confirmAndDeleteTask(task),
                      ),
                    ),
                  ).toList(),
              ],
            ),
          );
        },
      );
    }

    // provider.tasks already contains exactly the current page's data
    // (fetched server-side with offset + limit), so no client-side slicing.
    return ListView.builder(
      shrinkWrap: nested,
      physics: nested ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.only(left: 16, right: 16, top: 8, bottom: 16),
      itemCount: filteredTasks.length,
      itemBuilder: (context, index) {
        final task = filteredTasks[index];
        return TaskListTile(
          task: task,
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => ProjectTaskDetailScreen(task: task),
              ),
            ).then((_) {
              if (context.mounted) {
                context.read<TaskProvider>().fetchAllTasks(
                  forceRefresh: true,
                  quickFilter: _currentFilter,
                );
              }
            });
          },
          isAdmin: context.read<ProfileProvider>().isProjectManager,
          onDelete: () => _confirmAndDeleteTask(task),
        );
      },
    );
  }

  Future<void> _confirmAndDeleteTask(TaskModel task) =>
      confirmAndDeleteTask(context, task);

  Widget _buildKanbanShimmer(bool isDark) {
    // Tasks tab headers: a wide project-name pill and only the "+" button.
    return ShimmerLoading.kanbanBoard(
      showStageMenu: false,
      pillWidths: const [150, 120, 140],
    );
  }

  Widget _buildShimmer(bool isDark, {bool nested = false}) {
    return ShimmerLoading(
      isDark: isDark,
      child: ListView.builder(
        shrinkWrap: nested,
        physics: nested ? const NeverScrollableScrollPhysics() : const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(left: 16, right: 16, top: 8, bottom: 16),
        itemCount: 6,
        itemBuilder: (_, i) =>
            ShimmerLoading.taskListCard(isDark: isDark, index: i),
      ),
    );
  }
}

/// Describes how tasks are split into kanban columns for a group-by choice: the
/// column definitions plus functions mapping a task to its column.
class KanbanGroupConfig {
  /// Column definitions, each with an `id` and `name`.
  final List<Map<String, dynamic>> stages;
  /// Returns the id of the column a task belongs to.
  final int Function(TaskModel) getStageId;
  /// Returns the name of the column a task belongs to.
  final String Function(TaskModel) getStageName;

  KanbanGroupConfig({
    required this.stages,
    required this.getStageId,
    required this.getStageName,
  });
}
