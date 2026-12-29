import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:mobo_project/features/company/widgets/company_selector_widget.dart';
import 'package:mobo_project/features/profile/pages/profile_screen.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/core/routing/page_transition.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../project/provider/project_provider.dart';
import '../../project/provider/task_provider.dart';
import '../provider/timesheet_provider.dart';
import '../widgets/timer_save_dialog.dart';
import '../widgets/timesheet_list_tile.dart';
import 'timesheet_entry_screen.dart';
import 'timesheet_detail_screen.dart';
import '../../../core/widgets/premium_filter_bottom_sheet.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:mobo_project/core/shared/widgets/app_empty_state.dart';
import 'package:mobo_project/core/shared/widgets/app_error_state.dart';
import 'package:mobo_project/core/shared/widgets/mobo_search_bar.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_project/core/shared/widgets/filters/active_filters_badge.dart';
import 'package:mobo_project/core/shared/widgets/filters/group_by_pill.dart';
import 'package:mobo_project/core/shared/widgets/pagination/pagination_controls.dart';

/// Main timesheet list: search, filters, group-by, pagination, pull-to-refresh, and a floating button
/// to start a timer or add an entry manually.
class TimesheetListScreen extends StatefulWidget {
  const TimesheetListScreen({super.key});

  @override
  State<TimesheetListScreen> createState() => _TimesheetListScreenState();
}

/// State for [TimesheetListScreen]; manages the debounced search and expanded group state.
class _TimesheetListScreenState extends State<TimesheetListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Map<String, bool> _groupExpanded = {};
  Timer? _searchDebounce;

  void _toggleGroup(String groupName) {
    setState(() {
      _groupExpanded[groupName] = !(_groupExpanded[groupName] ?? false);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tsProvider = context.read<TimesheetProvider>();
      tsProvider.fetchTimesheets();
      context.read<ProfileProvider>().fetchUserProfile();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }



  bool isSvgBytes(Uint8List bytes) {
    final str = utf8.decode(bytes, allowMalformed: true);
    return str.contains('<svg');
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TimesheetProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: _buildAppBar(provider, isDark),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: _buildHeader(isDark, provider),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => provider.fetchTimesheets(forceRefresh: true),
              color: ColorConstants.primaryRed,
              child: _buildScrollableBody(provider, isDark),
            ),
          ),
        ],
      ),
      floatingActionButton: _buildFAB(provider),
    );
  }

  Widget _buildScrollableBody(TimesheetProvider provider, bool isDark) {
    // Last load was empty: show the "no data" screen straight away (it
    // re-checks in the background) instead of flashing a skeleton.
    if (provider.isKnownEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: _buildEmptyState(isDark, provider)),
          ),
        ),
      );
    }

    if ((provider.isLoading && provider.timesheets.isEmpty) ||
        provider.isRefreshing) {
      // The cards shimmer themselves (ShimmerLoading.layered), so no outer
      // ShimmerLoading wrapper — it would tint the placeholders away.
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          children: List.generate(
            7,
            (i) => ShimmerLoading.timesheetCard(isDark: isDark, index: i),
          ),
        ),
      );
    }

    if (provider.errorMessage != null && provider.allTimesheets.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: AppErrorState(
                  title: 'Failed to load timesheets',
                  subtitle: provider.errorMessage!,
                  onRetry: () => provider.fetchTimesheets(forceRefresh: true),
                ),
              ),
            ),
          );
        },
      );
    }

    final filtered = _getFilteredTimesheets(provider.allTimesheets);
    if (filtered.isEmpty) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(child: _buildEmptyState(isDark, provider)),
            ),
          );
        },
      );
    }

    if (provider.selectedGroupBy == null ||
        provider.selectedGroupBy!.isEmpty) {
      return ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: filtered.length,
        itemBuilder: (context, index) => _buildTile(filtered[index], provider),
      );
    }

    final grouped = _groupTimesheets(filtered, provider.selectedGroupBy);
    final keys = grouped.keys.toList();

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: keys.length,
      itemBuilder: (context, index) {
        final groupKey = keys[index];
        final items = grouped[groupKey]!;
        final headerLabel = _groupHeaderLabel(
          provider.selectedGroupBy,
          groupKey,
          items.first,
        );
        final totalHours = items.fold(0.0, (sum, ts) => sum + ts.unitAmount);
        final isExpanded = _groupExpanded[groupKey] ?? true;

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
                onTap: () => _toggleGroup(groupKey),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              headerLabel,
                              style: TextStyle(
                                color: isDark ? Colors.white : Colors.black,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${items.length} ${items.length == 1 ? 'entry' : 'entries'}',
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
                      Text(
                        '${totalHours.toStringAsFixed(1)}h',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        isExpanded
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ],
                  ),
                ),
              ),
              if (isExpanded)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    children:
                        items.map((ts) => _buildTile(ts, provider)).toList(),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(TimesheetProvider provider, bool isDark) {
    return AppBar(
      automaticallyImplyLeading: false,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 16,
      title: Text(
        'Timesheets',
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
            context.read<TimesheetProvider>().fetchTimesheets(
              forceRefresh: true,
            );
            context.read<ProfileProvider>().fetchUserProfile(
              forceRefresh: true,
            );
          },
        ),
        IconButton(
          icon: Consumer<ProfileProvider>(
            builder: (context, profile, _) {
              if (profile.userAvatar != null) {
                return CircleAvatar(
                  radius: 18,
                  child: profile.userAvatar != null
                      ? isSvgBytes(profile.userAvatar!)
                            ? ClipOval(
                                child: SvgPicture.memory(
                                  profile.userAvatar!,
                                  width: 40,
                                  height: 40,
                                  fit: BoxFit.cover,
                                ),
                              )
                            : ClipOval(
                                child: Image.memory(
                                  profile.userAvatar!,
                                  width: 40,
                                  height: 40,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => HugeIcon(
                                    icon: HugeIcons.strokeRoundedUser,
                                    color: Colors.white,
                                  ),
                                ),
                              )
                      : HugeIcon(
                          icon: HugeIcons.strokeRoundedUser,
                          color: Colors.white,
                        ),
                );
              }
              return HugeIcon(
                icon: HugeIcons.strokeRoundedUserCircle,
                color: isDark ? Colors.white : ColorConstants.mainBlack,
                size: 28,
              );
            },
          ),
          onPressed: () => Navigator.push(
            context,
            dynamicRoute(context, const ProfileScreen()),
          ),
        ),
        const SizedBox(width: 6),
      ],
    );
  }



  Widget _buildHeader(bool isDark, TimesheetProvider provider) {
    return Column(
      children: [
        MoboSearchBar(
          controller: _searchController,
          hintText: 'Search by project, task or description',
          hasActiveFilter: provider.selectedFilters.isNotEmpty,
          onFilterTap: () {
            FocusScope.of(context).unfocus();
            _openFilterGroupBySheet(provider, context);
          },
          onChanged: (value) {
            setState(() {});
            // Wait for typing to actually pause instead of hitting the
            // server on every keystroke.
            _searchDebounce?.cancel();
            _searchDebounce = Timer(const Duration(milliseconds: 500), () {
              provider.fetchTimesheets(
                forceRefresh: true,
                search: value,
                page: 0,
              );
            });
          },
        ),
        const SizedBox(height: 10),
        // Secondary header: filters/title + view selector + pagination
        _buildSecondaryHeader(isDark, provider),
      ],
    );
  }

  Widget _buildSecondaryHeader(bool isDark, TimesheetProvider provider) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: MediaQuery.of(context).size.width - 32,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildActiveFiltersOrTitle(isDark, provider),
              const SizedBox(width: 8),
              _buildPaginationControls(isDark, provider),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaginationControls(bool isDark, TimesheetProvider provider) {
    if (provider.totalCount <= provider.itemsPerPage) return const SizedBox.shrink();
    final canPrev = provider.currentPage > 0;
    final canNext =
        (provider.currentPage + 1) * provider.itemsPerPage < provider.totalCount;
    return PaginationControls(
      isDark: isDark,
      canGoToPreviousPage: canPrev,
      canGoToNextPage: canNext,
      onPreviousPage: () => provider.previousPage(),
      onNextPage: () => provider.nextPage(),
      paginationText:
          '${_getPageRange(provider.currentPage, provider.itemsPerPage, provider.totalCount)} / ${provider.totalCount}',
    );
  }

  Widget _buildActiveFiltersOrTitle(bool isDark, TimesheetProvider provider) {
    final hasFilters = provider.selectedFilters.isNotEmpty;
    final hasGroupBy = (provider.selectedGroupBy?.isNotEmpty ?? false);

    if (!hasFilters && !hasGroupBy) {
      return Text(
        "My Timesheets",
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : Colors.black87,
        ),
      );
    }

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
            GroupByPill(
              label: provider.selectedGroupBy!
                  .split('_')
                  .map((word) => word.isNotEmpty
                      ? '${word[0].toUpperCase()}${word.substring(1)}'
                      : '')
                  .join(' '),
              isDark: isDark,
            ),
          ],
        ],
      ),
    );
  }

  String _getPageRange(int page, int perPage, int total) {
    if (total == 0) return "0";
    final start = page * perPage + 1;
    int end = start + perPage - 1;
    if (end > total) end = total;
    return "$start-$end";
  }

  void _openFilterGroupBySheet(
    TimesheetProvider provider,
    BuildContext context,
  ) {
    final Map<String, String> filterTechnicalNames = {
      "Today": "filter_today",
      "Yesterday": "filter_yesterday",
      "This Week": "filter_this_week",
      "This Month": "filter_this_month",
    };

    final List<FilterGroup> filterGroups = [
      FilterGroup(
        title: "Filters",
        options: filterTechnicalNames.keys.map((label) {
          final tech = filterTechnicalNames[label]!;
          return FilterOption(
            title: label,
            value: provider.selectedFilters[tech] == true,
          );
        }).toList(),
      ),
    ];

    final Map<String, String> groupTechnicalNames = {
      "Project": "project",
      "Ancestor Task": "ancestor_task",
      "Task": "task",
      "Date": "date",
    };

    final Map<String, String> groupSubtitles = {
      "Project": "Group entries by project",
      "Ancestor Task": "Group by top-level parent task",
      "Task": "Group entries by task",
      "Date": "Group entries by date",
    };

    final List<FilterGroup> groupByOptions = [
      FilterGroup(
        title: "Group By",
        options: groupTechnicalNames.keys.map((label) {
          final tech = groupTechnicalNames[label]!;
          return FilterOption(
            title: label,
            subtitle: groupSubtitles[label],
            value: provider.selectedGroupBy == tech,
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
        final Map<String, dynamic> newFilters = {};
        filterTechnicalNames.forEach((label, tech) {
          final key = 'filters_${label.toLowerCase().replaceAll(' ', '_')}';
          if (values[key] == true) newFilters[tech] = true;
        });

        String? newGroupBy;
        groupTechnicalNames.forEach((label, tech) {
          final key = 'group_by_${label.toLowerCase().replaceAll(' ', '_')}';
          if (values[key] == true) newGroupBy = tech;
        });

        provider.selectedGroupBy = newGroupBy;
        provider.fetchTimesheets(
          forceRefresh: true,
          filters: newFilters,
        );
      },
    );
  }

  List<dynamic> _getFilteredTimesheets(List<dynamic> timesheets) {
    return timesheets;
  }



  Widget _buildTile(dynamic ts, TimesheetProvider provider) {
    return TimesheetListTile(
      ts: ts,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => TimesheetDetailScreen(timesheet: ts),
        ),
      ),
      isAdmin: false,
    );
  }

  Map<String, List<dynamic>> _groupTimesheets(
    List<dynamic> timesheets,
    String? groupBy,
  ) {
    final Map<String, List<dynamic>> grouped = {};
    for (final ts in timesheets) {
      String key;
      switch (groupBy) {
        case 'project':
          key = ts.projectName ?? 'Undefined Project';
          break;
        case 'task':
        case 'ancestor_task':
          key = ts.taskName ?? 'No Task';
          break;
        case 'date':
        default:
          key = DateFormat('yyyy-MM-dd').format(ts.date);
      }
      grouped.putIfAbsent(key, () => []).add(ts);
    }
    return grouped;
  }

  String _groupHeaderLabel(String? groupBy, String key, dynamic firstItem) {
    switch (groupBy) {
      case 'project':
      case 'task':
      case 'ancestor_task':
        return key;
      case 'date':
      default:
        final isToday = key == DateFormat('yyyy-MM-dd').format(DateTime.now());
        return isToday
            ? 'Today'
            : DateFormat('EEEE, MMM dd').format(firstItem.date);
    }
  }

  Widget _buildEmptyState(bool isDark, TimesheetProvider provider) {
    final hasFilters = provider.selectedFilters.isNotEmpty;
    final hasGroupBy = (provider.selectedGroupBy?.isNotEmpty ?? false);
    final showClearFilters = hasFilters || hasGroupBy;

    return AppEmptyState(
      title: showClearFilters ? 'No timesheets found' : 'No timesheets yet',
      subtitle: showClearFilters
          ? 'Try adjusting your filter'
          : 'Start a timer or log time to begin tracking!',
      onAction: showClearFilters
          ? () {
              // Scope matches the filter sheet's own "Clear All" and the
              // Projects screen's empty-state button — filters and
              // group-by only, leaving a typed search term in place.
              provider.selectedFilters.clear();
              provider.selectedGroupBy = null;
              provider.fetchTimesheets(forceRefresh: true, filters: {});
              setState(() {});
            }
          : null,
    );
  }

  // Legacy _buildTimesheetCard removed

  Widget _buildFAB(TimesheetProvider provider) {
    final bool idle = !provider.isTimerRunning &&
        provider.currentDuration == Duration.zero;
    if (!idle) {
      return FloatingActionButton(
        heroTag: 'fab_manual_add_timer_running',
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const TimesheetEntryScreen()),
        ),
        backgroundColor: ColorConstants.primaryRed,
        child: const HugeIcon(
          icon: HugeIcons.strokeRoundedCalendarAdd01,
          color: Colors.white,
          size: 28,
        ),
      );
    }

    return ExpandableFab(
      isDark: isDarkMode,
      onTimerTap: () => _showStartTimerSheet(),
      onManualTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const TimesheetEntryScreen()),
      ),
    );
  }



  bool get isDarkMode => Theme.of(context).brightness == Brightness.dark;
  int? _selectedProjectId;
  String? _selectedProjectName;
  List<dynamic> _projectTasks = [];
  bool _isLoadingTasks = false;

  void _showStartTimerSheet() {
    final projectProvider = context.read<ProjectProvider>();
    final taskProvider = context.read<TaskProvider>();
    final isDark = isDarkMode;

    _selectedProjectId = null;
    _selectedProjectName = null;
    _projectTasks = [];
    _isLoadingTasks = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setModalState) {
            final screenH = MediaQuery.of(context).size.height;
            final bottomPad = MediaQuery.of(context).padding.bottom;
            final projects = projectProvider.projects;

            // local search state
            String _projectSearch = '';
            String _taskSearch = '';

            return StatefulBuilder(
              builder: (context, setInner) {
                final filteredProjects = _projectSearch.isEmpty
                    ? projects
                    : projects
                        .where((p) => p.displayName
                            .toLowerCase()
                            .contains(_projectSearch.toLowerCase()))
                        .toList();

                final filteredTasks = _taskSearch.isEmpty
                    ? _projectTasks
                    : _projectTasks
                        .where((t) => (t.name as String)
                            .toLowerCase()
                            .contains(_taskSearch.toLowerCase()))
                        .toList();

                final isProjectStep = _selectedProjectId == null;

                return Container(
                  constraints: BoxConstraints(maxHeight: screenH * 0.82),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ── Handle ──────────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 4),
                        child: Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.grey[700]
                                  : Colors.grey[300],
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                      // ── Header ──────────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                        child: Row(
                          children: [
                            if (!isProjectStep)
                              GestureDetector(
                                onTap: () => setModalState(() {
                                  _selectedProjectId = null;
                                  _selectedProjectName = null;
                                }),
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: Icon(
                                    Icons.arrow_back_rounded,
                                    size: 22,
                                    color: isDark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                              ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isProjectStep
                                        ? 'Select Project'
                                        : 'Select Task',
                                    style: GoogleFonts.manrope(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? Colors.white
                                          : Colors.black,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isProjectStep
                                        ? 'Choose a project to start the timer'
                                        : _selectedProjectName ?? '',
                                    style: GoogleFonts.manrope(
                                      fontSize: 13,
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey[500],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      // ── Search box ──────────────────────────────────────
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: TextField(
                          onChanged: (v) => setInner(() => isProjectStep
                              ? _projectSearch = v
                              : _taskSearch = v),
                          style: GoogleFonts.manrope(
                            fontSize: 14,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                          decoration: InputDecoration(
                            hintText: isProjectStep
                                ? 'Search projects...'
                                : 'Search tasks...',
                            hintStyle: GoogleFonts.manrope(
                              fontSize: 14,
                              color: isDark
                                  ? Colors.grey[500]
                                  : Colors.grey[400],
                            ),
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF2A2A2A)
                                : const Color(0xFFF2F4F6),
                            prefixIcon: Icon(Icons.search_rounded,
                                size: 20,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[500]),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      Divider(
                        height: 16,
                        color: isDark
                            ? Colors.grey[800]
                            : const Color(0xFFEEEEEE),
                      ),
                      // ── List ───────────────────────────────────────────
                      if (_isLoadingTasks)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (isProjectStep)
                        Flexible(
                          child: filteredProjects.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 40),
                                  child: Center(
                                    child: Text(
                                      'No projects found',
                                      style: GoogleFonts.manrope(
                                        fontSize: 14,
                                        color: Colors.grey[500],
                                      ),
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  padding: EdgeInsets.fromLTRB(
                                      16, 4, 16, bottomPad + 16),
                                  shrinkWrap: true,
                                  itemCount: filteredProjects.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 8),
                                  itemBuilder: (context, index) {
                                    final project =
                                        filteredProjects[index];
                                    return TweenAnimationBuilder<double>(
                                      tween: Tween(begin: 0.0, end: 1.0),
                                      duration: Duration(
                                          milliseconds: 180 + index * 30),
                                      curve: Curves.easeOut,
                                      builder: (context, v, child) =>
                                          Opacity(
                                        opacity: v,
                                        child: Transform.translate(
                                          offset: Offset(0, 12 * (1 - v)),
                                          child: child,
                                        ),
                                      ),
                                      child: _ProjectTaskTile(
                                        icon: Icons.folder_outlined,
                                        title: project.displayName,
                                        isDark: isDark,
                                        onTap: () async {
                                          setModalState(() {
                                            _selectedProjectId = project.id;
                                            _selectedProjectName =
                                                project.displayName;
                                            _isLoadingTasks = true;
                                          });
                                          try {
                                            final tasks = await taskProvider
                                                .fetchTasksForProject(
                                                    project.id);
                                            setModalState(() {
                                              _projectTasks = tasks;
                                              _isLoadingTasks = false;
                                            });
                                          } catch (e) {
                                            setModalState(() =>
                                                _isLoadingTasks = false);
                                          }
                                        },
                                      ),
                                    );
                                  },
                                ),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            padding: EdgeInsets.fromLTRB(
                                16, 4, 16, bottomPad + 16),
                            shrinkWrap: true,
                            itemCount: filteredTasks.length + 1,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              // index 0 = "Just the Project"
                              if (index == 0) {
                                return TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0.0, end: 1.0),
                                  duration:
                                      const Duration(milliseconds: 180),
                                  curve: Curves.easeOut,
                                  builder: (context, v, child) => Opacity(
                                    opacity: v,
                                    child: Transform.translate(
                                      offset: Offset(0, 12 * (1 - v)),
                                      child: child,
                                    ),
                                  ),
                                  child: _ProjectTaskTile(
                                    icon: Icons.work_outline,
                                    title: 'Just the Project',
                                    subtitle:
                                        'Start timer without a specific task',
                                    isDark: isDark,
                                    onTap: () => _startTheTimer(
                                      context,
                                      _selectedProjectId!,
                                      null,
                                      _selectedProjectName,
                                      null,
                                    ),
                                  ),
                                );
                              }
                              final task = filteredTasks[index - 1];
                              return TweenAnimationBuilder<double>(
                                tween: Tween(begin: 0.0, end: 1.0),
                                duration: Duration(
                                    milliseconds: 180 + index * 30),
                                curve: Curves.easeOut,
                                builder: (context, v, child) => Opacity(
                                  opacity: v,
                                  child: Transform.translate(
                                    offset: Offset(0, 12 * (1 - v)),
                                    child: child,
                                  ),
                                ),
                                child: _ProjectTaskTile(
                                  icon: Icons.task_alt_outlined,
                                  title: task.name,
                                  subtitle: task.stageName,
                                  isDark: isDark,
                                  onTap: () => _startTheTimer(
                                    context,
                                    _selectedProjectId!,
                                    task.id,
                                    _selectedProjectName,
                                    task.name,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }




  Future<void> _startTheTimer(BuildContext ctx, int projectId, int? taskId, String? projectName, String? taskName) async {
    final tsProvider = context.read<TimesheetProvider>();

    Future<void> startThis() async {
      try {
        await tsProvider.startTimer(
          projectId: projectId,
          taskId: taskId,
          projectName: projectName,
          taskName: taskName,
        );
        if (!mounted) return;
        CustomSnackbar.showSuccess(
          context,
          taskName != null ? 'Timer started for $taskName' : 'Timer started for $projectName',
        );
      } catch (e) {
        if (!mounted) return;
        CustomSnackbar.showError(context, 'Failed to start timer: $e');
      }
    }

    // Close the picker sheet first so the dialog / snackbar render cleanly.
    if (ctx.mounted) Navigator.pop(ctx);

    if (tsProvider.isTimerActive && tsProvider.activeTaskId != taskId) {
      if (!mounted) return;
      await showTimerSwitchSaveDialog(
        context,
        tsProvider,
        previousTaskName: tsProvider.activeTaskName,
        newTaskName: taskName,
        onSaved: () {
          startThis();
        },
      );
    } else {
      await startThis();
    }
  }
}



/// Expandable Floating Action Button for selecting recording type.
class ExpandableFab extends StatefulWidget {
  final bool isDark;
  /// Called when the timer option is chosen.
  final VoidCallback onTimerTap;
  /// Called when the manual-entry option is chosen.
  final VoidCallback onManualTap;

  const ExpandableFab({
    super.key,
    required this.isDark,
    required this.onTimerTap,
    required this.onManualTap,
  });

  @override
  State<ExpandableFab> createState() => _ExpandableFabState();
}

/// State for [ExpandableFab]; drives the expand/collapse animation.
class _ExpandableFabState extends State<ExpandableFab>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _expandAnimation;
  bool _isOpen = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      value: 0.0,
      duration: const Duration(milliseconds: 250),
      vsync: this,
    );
    _expandAnimation = CurvedAnimation(
      curve: Curves.fastOutSlowIn,
      reverseCurve: Curves.easeOutQuad,
      parent: _controller,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _isOpen = !_isOpen;
      if (_isOpen) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (_isOpen) ...[
          _buildAction(
            icon: HugeIcons.strokeRoundedPlay,
            label: 'Timer Recording',
            onTap: () {
              _toggle();
              widget.onTimerTap();
            },
          ),
          const SizedBox(height: 12),
          _buildAction(
            icon: HugeIcons.strokeRoundedCalendarAdd01,
            label: 'Manual Recording',
            onTap: () {
              _toggle();
              widget.onManualTap();
            },
          ),
          const SizedBox(height: 12),
        ],
        _buildTapToOpenFab(),
      ],
    );
  }

  Widget _buildAction({
    required dynamic icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return SizeTransition(
      sizeFactor: _expandAnimation,
      axisAlignment: -1.0,
      child: FadeTransition(
        opacity: _expandAnimation,
        child: Align(
          alignment: Alignment.centerRight,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: widget.isDark ? Colors.grey[800] : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 8,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: widget.isDark ? Colors.white : Colors.black87,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              FloatingActionButton(
                heroTag: label,
                backgroundColor: ColorConstants.primaryRed,
                foregroundColor: Colors.white,
                elevation: 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                onPressed: onTap,
                child: HugeIcon(
                  icon: icon,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTapToOpenFab() {
    return FloatingActionButton(
      heroTag: 'main_expandable_fab',
      onPressed: _toggle,
      backgroundColor: ColorConstants.primaryRed,
      foregroundColor: Colors.white,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: HugeIcon(
        icon: _isOpen
            ? HugeIcons.strokeRoundedCancel01
            : HugeIcons.strokeRoundedClock05,
        color: Colors.white,
        size: 28,
      ),
    );
  }
}

// ── Reusable tile for project / task rows ────────────────────────────────────

/// Tappable row for a project or task in the timer-start picker sheet.
class _ProjectTaskTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool isDark;
  final VoidCallback onTap;

  const _ProjectTaskTile({
    required this.icon,
    required this.title,
    required this.isDark,
    required this.onTap,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.grey[50],
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.07)
                  : Colors.grey[200]!,
              width: 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: ColorConstants.primaryRed.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: ColorConstants.primaryRed, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.manrope(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: GoogleFonts.manrope(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[500],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: isDark ? Colors.grey[500] : Colors.grey[400],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
