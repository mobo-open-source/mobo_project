import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:mobo_project/features/company/widgets/company_selector_widget.dart';
import 'package:mobo_project/features/profile/pages/profile_screen.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/core/routing/page_transition.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_project/core/widgets/premium_filter_bottom_sheet.dart';
import '../../../core/config/app_colors.dart' as AppTheme;
import '../../../core/models/app_error.dart';
import '../../../core/widgets/odoo_avatar_widget.dart';
import '../model/project_model.dart';
import '../provider/project_provider.dart';
import 'project_edit_screen.dart';
import 'task_kanban_screen.dart';
import 'package:mobo_project/core/shared/widgets/app_empty_state.dart';
import 'package:mobo_project/core/shared/widgets/app_error_state.dart';
import 'package:mobo_project/core/shared/widgets/mobo_search_bar.dart';
import 'package:mobo_project/core/shared/widgets/filters/active_filters_badge.dart';
import 'package:mobo_project/core/shared/widgets/filters/group_by_pill.dart';

/// Main "Projects" screen: a searchable, filterable and groupable paged list of
/// projects loaded through [ProjectProvider]. Opening a project shows its tasks.
class ProjectListScreen extends StatefulWidget {
  const ProjectListScreen({super.key});

  @override
  State<ProjectListScreen> createState() => _ProjectListScreenState();
}

class _ProjectListScreenState extends State<ProjectListScreen> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProjectProvider>().fetchProjects();
      context.read<ProfileProvider>().fetchUserProfile();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final projectProvider = context.watch<ProjectProvider>();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: false,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        title: Text(
          'Projects',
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
              context.read<ProjectProvider>().fetchProjects(forceRefresh: true);
              context.read<ProfileProvider>().fetchUserProfile(
                forceRefresh: true,
              );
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
      floatingActionButton: context.watch<ProfileProvider>().isProjectManager
          ? FloatingActionButton(
              heroTag: 'fab_project_list',
              onPressed: () async {
                final result = await Navigator.push(
                  context,
                  dynamicRoute(context, const ProjectEditScreen()),
                );
                if (result == true && context.mounted) {
                  context
                      .read<ProjectProvider>()
                      .fetchProjects(forceRefresh: true);
                }
              },
              backgroundColor: ColorConstants.primaryRed,
              child: const HugeIcon(
                  icon: HugeIcons.strokeRoundedFolderAdd,
                  color: Colors.white,
                  size: 28),
            )
          : null,
      body: Column(
        children: [
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                final provider = context.read<ProjectProvider>();
                if (provider.isOfflineMode) {
                  CustomSnackbar.showWarning(
                      context, "You're offline. Showing cached data.");
                  return;
                }
                await provider.fetchProjects(forceRefresh: true);
              },
              color: ColorConstants.primaryRed,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                    child: _buildHeader(isDark, projectProvider),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: _buildBody(projectProvider, isDark),
                  ),
                ],
              ),
            ),
          ),
          if (projectProvider.totalCount > projectProvider.itemsPerPage)
            _buildPaginationBar(isDark, projectProvider),
        ],
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────────

  List<ProjectModel> _getFilteredProjects(List<ProjectModel> projects) {
    final query = _searchController.text.toLowerCase();
    if (query.isEmpty) return projects;
    return projects.where((project) {
      return project.displayName.toLowerCase().contains(query) ||
          (project.partnerName?.toLowerCase().contains(query) ?? false);
    }).toList();
  }

  String _getPageRange(int page, int perPage, int total) {
    if (total == 0) return '0-0';
    final start = page * perPage + 1;
    final end = ((page + 1) * perPage).clamp(0, total);
    return '$start-$end';
  }

  // ── Header ───────────────────────────────────────────────────────────────────

  Widget _buildHeader(bool isDark, ProjectProvider provider) {
    return Column(
      children: [
        MoboSearchBar(
          controller: _searchController,
          hintText: 'Search by project name or customer',
          hasActiveFilter: provider.selectedFilters.isNotEmpty,
          onFilterTap: () => _openFilterGroupBySheet(provider, context),
          onChanged: (value) {
            setState(() {});
            // Wait for typing to actually pause instead of hitting the
            // server on every keystroke.
            _searchDebounce?.cancel();
            _searchDebounce = Timer(const Duration(milliseconds: 500), () {
              provider.fetchProjects(search: value, page: 0);
            });
          },
        ),
        const SizedBox(height: 10),
        _buildSecondaryHeader(isDark, provider),
      ],
    );
  }

  Widget _buildSecondaryHeader(bool isDark, ProjectProvider provider) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        children: [
          Expanded(child: _buildActiveFiltersOrTitle(isDark, provider)),
        ],
      ),
    );
  }

  Widget _buildActiveFiltersOrTitle(bool isDark, ProjectProvider provider) {
    final hasFilters = provider.selectedFilters.isNotEmpty;
    final hasGroupBy = provider.selectedGroupBy?.isNotEmpty ?? false;

    if (!hasFilters && !hasGroupBy) {
      return Text(
        'My Projects',
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white : Colors.black87,
        ),
      );
    }

    String? groupDisplayName;
    if (hasGroupBy) {
      const groupMap = {
        'Project Manager': 'manager',
        'Status': 'status',
        'Tags': 'tag',
        'Company': 'company',
      };
      groupDisplayName = groupMap.keys.firstWhere(
        (key) => groupMap[key] == provider.selectedGroupBy,
        orElse: () =>
            provider.selectedGroupBy!.replaceAll('_', ' '),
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
            GroupByPill(label: groupDisplayName ?? 'Group', isDark: isDark),
          ],
        ],
      ),
    );
  }

  Widget _buildPaginationBar(bool isDark, ProjectProvider provider) {
    final canPrev = provider.currentPage > 0;
    final canNext =
        (provider.currentPage + 1) * provider.itemsPerPage <
            provider.totalCount;
    final totalPages =
        (provider.totalCount / provider.itemsPerPage).ceil();
    final currentPage = provider.currentPage + 1;

    final barColor = isDark ? const Color(0xFF1E1E1E) : Colors.white;
    final activeColor = isDark ? Colors.white : Colors.black87;
    final borderColor =
        isDark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.07);

    return Container(
      decoration: BoxDecoration(
        color: barColor,
        border: Border(
          top: BorderSide(color: borderColor, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          // Prev button
          _paginationButton(
            icon: HugeIcons.strokeRoundedArrowLeft01,
            enabled: canPrev,
            isDark: isDark,
            onTap: canPrev ? () => provider.previousPage() : null,
          ),
          const SizedBox(width: 8),
          // Page indicator
          Expanded(
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[800] : Colors.grey[100],
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark ? Colors.grey[700]! : Colors.grey[200]!,
                  ),
                ),
                child: Text(
                  'Page $currentPage of $totalPages  ·  ${_getPageRange(provider.currentPage, provider.itemsPerPage, provider.totalCount)} / ${provider.totalCount}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: activeColor,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Next button
          _paginationButton(
            icon: HugeIcons.strokeRoundedArrowRight01,
            enabled: canNext,
            isDark: isDark,
            onTap: canNext ? () => provider.nextPage() : null,
          ),
        ],
      ),
    );
  }

  Widget _paginationButton({
    required dynamic icon,
    required bool enabled,
    required bool isDark,
    required VoidCallback? onTap,
  }) {
    final bg = isDark ? Colors.grey[800]! : Colors.grey[100]!;
    final border = isDark ? Colors.grey[700]! : Colors.grey[200]!;
    final iconColor = enabled
        ? (isDark ? Colors.white : Colors.black87)
        : (isDark ? Colors.grey[700]! : Colors.grey[300]!);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        child: Center(
          child: HugeIcon(icon: icon, size: 20, color: iconColor),
        ),
      ),
    );
  }

  // ── Filter sheet ─────────────────────────────────────────────────────────────

  void _openFilterGroupBySheet(
      ProjectProvider provider, BuildContext context) {
    final List<FilterGroup> filterGroups = [
      FilterGroup(
        title: 'Filters',
        options: [
          FilterOption(
            title: 'My Project',
            value: provider.selectedFilters['my_project'] == true,
          ),
          FilterOption(
            title: 'My Favorite',
            value: provider.selectedFilters['my_favorite'] == true,
          ),
          FilterOption(
            title: 'Unassigned',
            value: provider.selectedFilters['un_assign'] == true,
          ),
          FilterOption(
            title: 'Late Milestones',
            value: provider.selectedFilters['late_milestone'] == true,
          ),
          FilterOption(
            title: 'Archived',
            value: provider.selectedFilters['archived'] == true,
          ),
          FilterOption(
            title: 'Templates',
            value: provider.selectedFilters['templates'] == true,
          ),
        ],
      ),
    ];

    const groupTechnicalNames = {
      'Project Manager': 'manager',
      'Status': 'status',
      'Tags': 'tag',
      'Company': 'company',
      'Start Date': 'start_date',
      'End Date': 'end_date',
    };

    const groupSubtitles = {
      'Project Manager': 'Group by assigned project manager',
      'Status': 'Group by project status',
      'Tags': 'Group by project tags',
      'Company': 'Group by company',
      'Start Date': 'Group by project start date',
      'End Date': 'Group by project end date',
    };

    final List<FilterGroup> groupByOptions = [
      FilterGroup(
        title: 'Group By',
        options: groupTechnicalNames.keys.map((label) {
          final tech = groupTechnicalNames[label]!;
          final isSelected = provider.selectedGroupBy == tech;
          String? dateUnit;
          if (isSelected) {
            if (tech == 'start_date') {
              dateUnit = provider.selectedStartDateGroupUnit;
            } else if (tech == 'end_date') {
              dateUnit = provider.selectedEndDateGroupUnit;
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
          'my_project': values['filters_my_project'] ?? false,
          'my_favorite': values['filters_my_favorite'] ?? false,
          'un_assign': values['filters_unassigned'] ?? false,
          'late_milestone': values['filters_late_milestones'] ?? false,
          'archived': values['filters_archived'] ?? false,
          'templates': values['filters_templates'] ?? false,
        };
        final Map<String, dynamic> newFilters = {};
        rawFilters.forEach((key, value) {
          if (value) newFilters[key] = true;
        });

        String? newGroupBy;
        String? newStartDateUnit;
        String? newEndDateUnit;

        groupTechnicalNames.forEach((label, tech) {
          final key =
              'group_by_${label.toLowerCase().replaceAll(' ', '_')}';
          if (values[key] == true) {
            newGroupBy = tech;
            if (tech == 'start_date') {
              newStartDateUnit = values['${key}_value'];
            } else if (tech == 'end_date') {
              newEndDateUnit = values['${key}_value'];
            }
          }
        });

        provider.selectedGroupBy = newGroupBy;
        provider.selectedStartDateGroupUnit = newStartDateUnit;
        provider.selectedEndDateGroupUnit = newEndDateUnit;
        provider.fetchProjects(forceRefresh: true, filters: newFilters);
      },
    );
  }

  // ── List body ────────────────────────────────────────────────────────────────

  Widget _buildBody(ProjectProvider provider, bool isDark,
      {bool nested = false}) {
    // Last load was empty: show the "no data" screen straight away (it
    // re-checks in the background) instead of flashing a skeleton.
    if (provider.isKnownEmpty) {
      return _buildEmptyState(provider, isDark, showClearFilters: false);
    }

    if ((provider.isLoading && provider.projects.isEmpty) ||
        provider.isRefreshing) {
      return _buildShimmer(isDark, nested: nested);
    }

    if (provider.error != null) {
      return _buildErrorState(provider, isDark, provider.error!);
    }

    final filteredProjects = _getFilteredProjects(provider.projects);
    final hasFilters = provider.selectedFilters.isNotEmpty;
    final hasGroupBy = provider.selectedGroupBy?.isNotEmpty ?? false;

    if (filteredProjects.isEmpty) {
      return _buildEmptyState(
        provider,
        isDark,
        showClearFilters: hasFilters || hasGroupBy,
      );
    }

    if (provider.selectedGroupBy != null &&
        provider.selectedGroupBy!.isNotEmpty) {
      final grouped = _groupProjects(filteredProjects, provider);
      final groupKeys = grouped.keys.toList();

      return ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        clipBehavior: Clip.hardEdge,
        shrinkWrap: nested,
        physics: nested
            ? const NeverScrollableScrollPhysics()
            : const AlwaysScrollableScrollPhysics(),
        itemCount: groupKeys.length,
        itemBuilder: (context, index) {
          final groupName = groupKeys[index];
          final groupProjects = grouped[groupName]!;
          final isExpanded =
              provider.groupExpanded[groupName] ?? false;

          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[900] : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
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
                                  color: isDark
                                      ? Colors.white
                                      : Colors.black,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${groupProjects.length} project${groupProjects.length != 1 ? 's' : ''}',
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
                          color:
                              isDark ? Colors.white70 : Colors.black87,
                          size: 24,
                        ),
                      ],
                    ),
                  ),
                ),
                if (isExpanded)
                  ...groupProjects.map(
                    (project) => InkWell(
                      splashColor: Colors.transparent,
                      highlightColor: Colors.transparent,
                      onTap: () async {
                        await Navigator.push(
                          context,
                          dynamicRoute(
                            context,
                            TaskKanbanScreen(
                              projectId: project.id,
                              projectName: project.displayName,
                            ),
                          ),
                        );
                        if (context.mounted) {
                          context.read<ProjectProvider>().fetchProjects(forceRefresh: true);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16.0),
                        child: _projectCard(project, isDark),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      clipBehavior: Clip.hardEdge,
      shrinkWrap: nested,
      physics: nested ? const NeverScrollableScrollPhysics() : null,
      itemCount: filteredProjects.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return const SizedBox(height: 8);
        final project = filteredProjects[index - 1];
        return InkWell(
          splashColor: Colors.transparent,
          highlightColor: Colors.transparent,
          onTap: () async {
            await Navigator.push(
              context,
              dynamicRoute(
                context,
                TaskKanbanScreen(
                  projectId: project.id,
                  projectName: project.displayName,
                ),
              ),
            );
            if (context.mounted) {
              context.read<ProjectProvider>().fetchProjects(forceRefresh: true);
            }
          },
          child: _projectCard(project, isDark),
        );
      },
    );
  }

  Widget _buildEmptyState(
    ProjectProvider provider,
    bool isDark, {
    bool showClearFilters = false,
  }) {
    return AppEmptyState(
      title: 'No Projects found',
      subtitle: showClearFilters ? 'Try adjusting your filter' : '',
      onAction: showClearFilters
          ? () {
              // Scope matches the filter sheet's own "Clear All" exactly —
              // filters and group-by only. It used to also wipe the search
              // box, which the sheet's button never did despite both being
              // labeled "Clear All Filters" — a stray search wouldn't be
              // expected to disappear just because a filter got cleared.
              provider.selectedFilters.clear();
              provider.selectedGroupBy = null;
              provider.selectedStartDateGroupUnit = null;
              provider.selectedEndDateGroupUnit = null;
              provider.fetchProjects(forceRefresh: true);
              setState(() {});
            }
          : null,
    );
  }

  Widget _buildErrorState(
    ProjectProvider provider,
    bool isDark,
    AppError error,
  ) {
    return AppErrorState(
      title: error.title,
      subtitle: error.subtitle,
      onRetry: () => provider.fetchProjects(forceRefresh: true),
    );
  }

  // ── Grouping ─────────────────────────────────────────────────────────────────

  Map<String, List<ProjectModel>> _groupProjects(
    List<ProjectModel> filteredProjects,
    ProjectProvider provider,
  ) {
    final groupBy = provider.selectedGroupBy;

    String Function(ProjectModel) getKey;

    if (groupBy == null) {
      getKey = (p) => p.stageName ?? 'No Stage';
    } else if (groupBy == 'manager') {
      getKey = (p) => p.userName ?? 'No Manager';
    } else if (groupBy == 'company') {
      getKey = (p) => p.companyName ?? 'No Company';
    } else if (groupBy == 'tag') {
      getKey = (p) =>
          p.tags.isNotEmpty ? p.tags.first.name : 'No Tag';
    } else if (groupBy == 'status') {
      getKey = (p) => _getStatusLabel(p.lastUpdateStatus);
    } else if (groupBy == 'start_date') {
      final unit = provider.selectedStartDateGroupUnit ?? 'month';
      getKey = (p) {
        if (p.dateStart == null) return 'No Date';
        return _dateGroupKey(p.dateStart!, unit);
      };
    } else if (groupBy == 'end_date') {
      final unit = provider.selectedEndDateGroupUnit ?? 'month';
      getKey = (p) {
        if (p.date == null) return 'No Date';
        return _dateGroupKey(p.date!, unit);
      };
    } else {
      getKey = (p) => p.stageName ?? 'No Stage';
    }

    final Map<String, List<ProjectModel>> grouped = {};
    for (final p in filteredProjects) {
      grouped.putIfAbsent(getKey(p), () => []).add(p);
    }
    return grouped;
  }

  String _dateGroupKey(DateTime date, String unit) {
    switch (unit) {
      case 'year':
        return '${date.year}';
      case 'quarter':
        return 'Q${((date.month - 1) ~/ 3) + 1} ${date.year}';
      case 'month':
        return '${date.year}-${date.month}';
      case 'week':
        return 'Week ${((date.day - 1) ~/ 7) + 1} ${date.month}';
      default:
        return date.toIso8601String().split('T')[0];
    }
  }

  // ── Project card ─────────────────────────────────────────────────────────────

  Widget _projectCard(ProjectModel project, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.grey[850]! : Colors.grey[200]!,
          width: 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            // Project name + stage badge
            Row(
              children: [
                Expanded(
                  child: Text(
                    project.displayName,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.primaryColor,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (project.stageName != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: ColorConstants.primaryRed.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: ColorConstants.primaryRed.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      project.stageName!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: ColorConstants.primaryRed,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            // Partner name
            if (project.partnerName != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  project.partnerName!,
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            // Task count
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '${project.taskCount} Task${project.taskCount != 1 ? 's' : ''}',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ),
            // Tags
            if (project.tags.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 5.0,
                runSpacing: 4.0,
                children: project.tags.map<Widget>((tag) {
                  return Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: ColorConstants.primaryRed.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: ColorConstants.primaryRed.withValues(alpha: 0.35),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      tag.name,
                      style: const TextStyle(
                        color: ColorConstants.primaryRed,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 4),
            // Created / start date row
            Builder(builder: (context) {
              final date = project.createDate ?? project.dateStart;
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Created Date',
                    style: TextStyle(
                      fontSize: 13,
                      color:
                          isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                  Text(
                    date != null
                        ? '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'
                        : '--/--/--',
                    style: TextStyle(
                      fontSize: 13,
                      color:
                          isDark ? Colors.white60 : Colors.black54,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              );
            }),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  // ── Status helpers ───────────────────────────────────────────────────────────

  static const Map<String, String> _projectStatusLabels = {
    'at_risk': 'At Risk',
    'done': 'Complete',
    'off_track': 'Off Track',
    'on_hold': 'On Hold',
    'on_track': 'On Track',
    'to_define': 'Set Status',
  };

  String _getStatusLabel(String? status) {
    if (status == null ||
        status.isEmpty ||
        !_projectStatusLabels.containsKey(status)) {
      return _projectStatusLabels['to_define']!;
    }
    return _projectStatusLabels[status]!;
  }

  // ── Shimmer ──────────────────────────────────────────────────────────────────

  Widget _buildShimmer(bool isDark, {bool nested = false}) {
    // The cards shimmer themselves (ShimmerLoading.layered), so no outer
    // ShimmerLoading wrapper — it would tint the placeholders away.
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, left: 16, right: 16),
      clipBehavior: Clip.hardEdge,
      shrinkWrap: nested,
      physics: nested
          ? const NeverScrollableScrollPhysics()
          : const AlwaysScrollableScrollPhysics(),
      itemCount: 7,
      itemBuilder: (_, i) =>
          ShimmerLoading.projectListCard(isDark: isDark, index: i),
    );
  }
}
