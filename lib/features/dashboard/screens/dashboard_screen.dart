import 'package:mobo_project/core/shared/widgets/blinking_widget.dart';
import 'package:mobo_project/core/shared/widgets/dialogs/discard_timer_dialog.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_svg/svg.dart';
import 'package:mobo_project/core/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/features/project/provider/project_provider.dart';
import 'package:mobo_project/features/project/provider/task_provider.dart';
import 'package:mobo_project/features/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/features/project/model/task_model.dart';
import 'package:mobo_project/features/timesheet/model/timesheet_model.dart';
import 'package:mobo_project/core/providers/main_navigation_provider.dart';
import 'package:mobo_project/features/timesheet/widgets/weekly_goal_bar.dart';
import 'package:mobo_project/features/timesheet/widgets/timer_save_dialog.dart';
import 'package:mobo_project/core/services/review_service.dart';
import 'package:mobo_project/core/shared/widgets/timer_container.dart';
import '../../../features/profile/providers/profile_provider.dart';
import 'package:mobo_project/features/company/widgets/company_selector_widget.dart';
import 'package:mobo_project/features/company/providers/company_provider.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:mobo_project/features/profile/pages/profile_screen.dart';
import 'package:mobo_project/core/routing/page_transition.dart';
import 'package:mobo_project/core/exceptions/odoo_error_mapper.dart';
import 'package:mobo_project/main.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_project/features/project/screens/project_task_detail_screen.dart';
import 'package:mobo_project/features/timesheet/screens/timesheet_detail_screen.dart';
import 'package:mobo_project/features/timesheet/widgets/timer_stop_dialog.dart';

/// Home dashboard: welcome header, the running timer, quick-start actions, weekly hours chart and goal,
/// assigned tasks and today's timesheet entries. Shows a skeleton until the first full load completes.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

/// State for [DashboardScreen]; loads task, timesheet, project and profile data, refreshes on
/// back-navigation, and hosts the start-timer project/task picker sheet.
class _DashboardScreenState extends State<DashboardScreen> with RouteAware {
  // State for the Start Timer project/task picker sheet
  int? _selectedProjectId;
  String? _selectedProjectName;
  List<dynamic> _projectTasks = [];
  bool _isLoadingTasks = false;

  // False until the first full load (tasks, timesheets, projects, counts,
  // profile) has finished. While false the dashboard shows a skeleton instead
  // of the real cards, so the user never sees "0" placeholders that then jump
  // to the real numbers. Later refreshes keep showing the current data.
  bool _initialLoadDone = false;

  final ScrollController _scrollController = ScrollController();

  // Set when the floating timer chip was tapped before the cards were built
  // (the dashboard was still loading); handled once the first load is done.
  bool _scrollToTimerWhenReady = false;

  MainNavigationProvider? _navProvider;

  @override
  void initState() {
    super.initState();
    _navProvider = context.read<MainNavigationProvider>()
      ..addListener(_onNavigationChanged);
    // Created by the timer chip from another tab: the request is still waiting.
    _scrollToTimerWhenReady = _navProvider!.consumeTimerFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      routeObserver.subscribe(this, ModalRoute.of(context)!);
      _loadInitialData();
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted) {
          ReviewService().checkAndShowRating(context);
        }
      });
    });
  }

  @override
  void didPopNext() {
    // Back-navigation: silently refresh data without showing shimmer.
    // forceRefresh=true so providers always re-fetch, but stale-while-revalidate
    // means the shimmer only shows when the lists are actually empty.
    _loadInitialData();
  }

  @override
  void dispose() {
    _navProvider?.removeListener(_onNavigationChanged);
    _scrollController.dispose();
    routeObserver.unsubscribe(this);
    super.dispose();
  }

  /// The timer chip was tapped while this dashboard was already showing.
  void _onNavigationChanged() {
    if (_navProvider?.consumeTimerFocus() != true) return;
    if (_initialLoadDone) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToTimerCard());
    } else {
      _scrollToTimerWhenReady = true;
    }
  }

  /// Brings the running-timer card ("Project Overview", just under the welcome
  /// card) into view by scrolling to the top of the page. The page is a lazy
  /// list, so a block far below the viewport isn't built and can't be looked
  /// up; the top is always reachable and the timer card is visible from there.
  void _scrollToTimerCard() {
    if (!mounted || !_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.minScrollExtent,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  Future<void> _loadInitialData() async {
    final taskProvider = context.read<TaskProvider>();
    final timesheetProvider = context.read<TimesheetProvider>();
    final projectProvider = context.read<ProjectProvider>();
    final profileProvider = context.read<ProfileProvider>();
    final companyProvider = context.read<CompanyProvider>();
    // Load all data
    // Removed setState() here to prevent unnecessary flicker if data is already there

    try {
      await Future.wait([
        taskProvider.fetchDashboardTasks(forceRefresh: true),
        timesheetProvider.fetchDashboardTimesheets(forceRefresh: true),
        projectProvider.fetchProjects(forceRefresh: true),
        projectProvider.fetchUnfilteredTotalCount(),
        projectProvider.fetchOpenTasksCount(),
        profileProvider.fetchUserProfile(forceRefresh: true),
        // The AppBar's company selector only ever auto-retries once per
        // failure (see CompanySelectorWidget) — retry it here too on every
        // pull-to-refresh/back-navigation so it isn't left permanently stuck
        // if the server was unreachable on first load.
        if (companyProvider.companies.isEmpty) companyProvider.initialize(),
      ]).timeout(const Duration(seconds: 30));
    } catch (_) {
      // Offline, network error or timeout — cached data will be shown via
      // the providers.
    } finally {
      if (mounted && !_initialLoadDone) {
        setState(() => _initialLoadDone = true);
        if (_scrollToTimerWhenReady) {
          _scrollToTimerWhenReady = false;
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _scrollToTimerCard());
        }
      }
    }
  }

  // ── Start Timer sheet — identical UX to the Timesheet screen ──────────────

  void _showStartTimerSheet() {
    final projectProvider = context.read<ProjectProvider>();
    final taskProvider = context.read<TaskProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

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
                      // Handle
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 4),
                        child: Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: isDark ? Colors.grey[700] : Colors.grey[300],
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                      // Header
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
                                    color: isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                              ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isProjectStep ? 'Select Project' : 'Select Task',
                                    style: GoogleFonts.manrope(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                      color: isDark ? Colors.white : Colors.black,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    isProjectStep
                                        ? 'Choose a project to start the timer'
                                        : _selectedProjectName ?? '',
                                    style: GoogleFonts.manrope(
                                      fontSize: 13,
                                      color: isDark ? Colors.grey[400] : Colors.grey[500],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Search box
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
                              color: isDark ? Colors.grey[500] : Colors.grey[400],
                            ),
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF2A2A2A)
                                : const Color(0xFFF2F4F6),
                            prefixIcon: Icon(Icons.search_rounded,
                                size: 20,
                                color: isDark ? Colors.grey[400] : Colors.grey[500]),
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
                        color: isDark ? Colors.grey[800] : const Color(0xFFEEEEEE),
                      ),
                      // List
                      if (_isLoadingTasks)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (isProjectStep)
                        Flexible(
                          child: filteredProjects.isEmpty
                              ? Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 40),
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
                                  padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPad + 16),
                                  shrinkWrap: true,
                                  itemCount: filteredProjects.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                                  itemBuilder: (context, index) {
                                    final project = filteredProjects[index];
                                    return TweenAnimationBuilder<double>(
                                      tween: Tween(begin: 0.0, end: 1.0),
                                      duration: Duration(milliseconds: 180 + index * 30),
                                      curve: Curves.easeOut,
                                      builder: (context, v, child) => Opacity(
                                        opacity: v,
                                        child: Transform.translate(
                                          offset: Offset(0, 12 * (1 - v)),
                                          child: child,
                                        ),
                                      ),
                                      child: _DashTimerTile(
                                        icon: Icons.folder_outlined,
                                        title: project.displayName,
                                        isDark: isDark,
                                        onTap: () async {
                                          setModalState(() {
                                            _selectedProjectId = project.id;
                                            _selectedProjectName = project.displayName;
                                            _isLoadingTasks = true;
                                          });
                                          try {
                                            final tasks = await taskProvider
                                                .fetchTasksForProject(project.id);
                                            setModalState(() {
                                              _projectTasks = tasks;
                                              _isLoadingTasks = false;
                                            });
                                          } catch (e) {
                                            setModalState(() => _isLoadingTasks = false);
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
                            padding: EdgeInsets.fromLTRB(16, 4, 16, bottomPad + 16),
                            shrinkWrap: true,
                            itemCount: filteredTasks.length + 1,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              if (index == 0) {
                                return TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0.0, end: 1.0),
                                  duration: const Duration(milliseconds: 180),
                                  curve: Curves.easeOut,
                                  builder: (context, v, child) => Opacity(
                                    opacity: v,
                                    child: Transform.translate(
                                      offset: Offset(0, 12 * (1 - v)),
                                      child: child,
                                    ),
                                  ),
                                  child: _DashTimerTile(
                                    icon: Icons.work_outline,
                                    title: 'Just the Project',
                                    subtitle: 'Start timer without a specific task',
                                    isDark: isDark,
                                    onTap: () => _startDashTimer(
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
                                duration: Duration(milliseconds: 180 + index * 30),
                                curve: Curves.easeOut,
                                builder: (context, v, child) => Opacity(
                                  opacity: v,
                                  child: Transform.translate(
                                    offset: Offset(0, 12 * (1 - v)),
                                    child: child,
                                  ),
                                ),
                                child: _DashTimerTile(
                                  icon: Icons.task_alt_outlined,
                                  title: task.name,
                                  subtitle: task.stageName,
                                  isDark: isDark,
                                  onTap: () => _startDashTimer(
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

  Future<void> _startDashTimer(
    BuildContext ctx,
    int projectId,
    int? taskId,
    String? projectName,
    String? taskName,
  ) async {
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
          taskName != null
              ? 'Timer started for $taskName'
              : 'Timer started for $projectName',
        );
      } catch (e) {
        if (!mounted) return;
        CustomSnackbar.showError(
          context,
          'Failed to start timer: ${OdooErrorMapper.toUserMessage(e)}',
        );
      }
    }

    if (ctx.mounted) Navigator.pop(ctx);

    if (tsProvider.isTimerActive && tsProvider.activeTaskId != taskId) {
      if (!mounted) return;
      await showTimerSwitchSaveDialog(
        context,
        tsProvider,
        previousTaskName: tsProvider.activeTaskName,
        newTaskName: taskName,
        onSaved: () => startThis(),
      );
    } else {
      await startThis();
    }
  }

  /// Placeholder for everything below the welcome header while the first
  /// load is in flight; mirrors the real layout (stat grid, weekly goal,
  /// chart, quick actions, task and timesheet lists). Cards use
  /// [ShimmerLoading.layered] so their placeholders stay visible.
  Widget _buildDashboardSkeleton(bool isDark) {
    Widget title(double w) =>
        ShimmerLoading(isDark: isDark, child: ShimmerLoading.box(width: w, height: 20));

    Widget statCard() => ShimmerLoading.layered(
          isDark: isDark,
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerLoading.box(width: 44, height: 28),
                    const SizedBox(height: 12),
                    ShimmerLoading.box(width: 90, height: 16),
                    const SizedBox(height: 8),
                    ShimmerLoading.box(height: 12),
                    const SizedBox(height: 6),
                    ShimmerLoading.box(width: 70, height: 12),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              ShimmerLoading.box(width: 40, height: 40, radius: 12),
            ],
          ),
        );

    Widget listRow({required double trailingWidth}) => ShimmerLoading.layered(
          isDark: isDark,
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              ShimmerLoading.box(width: 40, height: 40, radius: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ShimmerLoading.box(height: 14),
                    const SizedBox(height: 6),
                    ShimmerLoading.box(width: 120, height: 12),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ShimmerLoading.box(width: trailingWidth, height: 20, radius: 10),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        title(150),
        const SizedBox(height: 15),
        GridView(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 16,
            crossAxisSpacing: 16,
            childAspectRatio: 175 / 151,
          ),
          children: List.generate(4, (_) => statCard()),
        ),
        const SizedBox(height: 14),
        // Weekly goal bar
        ShimmerLoading.layered(
          isDark: isDark,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ShimmerLoading.box(width: 44, height: 44, radius: 12),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerLoading.box(width: 110, height: 16),
                        const SizedBox(height: 6),
                        ShimmerLoading.box(width: 170, height: 12),
                      ],
                    ),
                  ),
                  ShimmerLoading.box(width: 40, height: 16),
                ],
              ),
              const SizedBox(height: 18),
              ShimmerLoading.box(height: 12, radius: 8),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ShimmerLoading.box(width: 70, height: 11),
                  ShimmerLoading.box(width: 60, height: 11),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Weekly hours chart
        ShimmerLoading.layered(
          isDark: isDark,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShimmerLoading.box(width: 130, height: 16),
              const SizedBox(height: 20),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final h in const [60.0, 90.0, 45.0, 110.0, 75.0, 30.0, 55.0])
                    ShimmerLoading.box(width: 28, height: h, radius: 6),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Quick start actions
        title(120),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 12),
              Expanded(
                child: ShimmerLoading.layered(
                  isDark: isDark,
                  height: 88,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ShimmerLoading.box(width: 28, height: 28, radius: 8),
                      const Spacer(),
                      ShimmerLoading.box(width: 60, height: 12),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        // Assigned tasks
        title(150),
        const SizedBox(height: 12),
        ...List.generate(3, (_) => listRow(trailingWidth: 28)),
        const SizedBox(height: 2),
        // Today's timesheet
        title(150),
        const SizedBox(height: 12),
        ...List.generate(2, (_) => listRow(trailingWidth: 34)),
      ],
    );
  }

  Widget _buildWeeklyGoal(TimesheetProvider provider, bool isDark) {
    return WeeklyGoalBar(loggedHours: provider.weeklyHours, isDark: isDark);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taskProvider = context.watch<TaskProvider>();
    final timesheetProvider = context.watch<TimesheetProvider>();
    final projectProvider = context.watch<ProjectProvider>();
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _loadInitialData,
        color: ColorConstants.primaryRed,
        backgroundColor: Colors.white,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
            _buildAppBar(isDark),
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (_initialLoadDone)
                    _buildWelcomeHeader(isDark)
                  else
                    _buildWelcomeSkeleton(isDark),
                  const SizedBox(height: 14),
                  if (!_initialLoadDone)
                    _buildDashboardSkeleton(isDark)
                  else ...[
                    _buildSummaryStats(
                      timesheetProvider,
                      projectProvider,
                      isDark,
                    ),
                    const SizedBox(height: 14),
                    _buildWeeklyGoal(timesheetProvider, isDark),
                    const SizedBox(height: 14),
                    _buildWeeklyHoursChart(timesheetProvider, isDark),
                    const SizedBox(height: 14),
                    _buildQuickStartActions(timesheetProvider, isDark),
                    const SizedBox(height: 14),
                    _buildAssignedTasks(taskProvider, isDark),
                    const SizedBox(height: 14),
                    _buildTodayTimesheet(timesheetProvider, isDark),
                  ],
                  // Item 4: respect the bottom safe area + bottom nav so
                  // the last card never tucks under the navigation bar.
                  SizedBox(height: 32 + MediaQuery.of(context).padding.bottom),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(bool isDark) {
    return SliverAppBar(
      automaticallyImplyLeading: false,
      pinned: true,
      expandedHeight: 0,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      titleSpacing: 16,
      title: Text(
        'Dashboard',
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
            _loadInitialData();
          },
        ),
        IconButton(
          icon: Consumer<ProfileProvider>(
            builder: (context, profile, _) {
              if (profile.userAvatar != null) {
                final bool isSvg = utf8
                    .decode(profile.userAvatar!, allowMalformed: true)
                    .contains('<svg');
                return CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.transparent,
                  child: ClipOval(
                    child: isSvg
                        ? SvgPicture.memory(
                            profile.userAvatar!,
                            fit: BoxFit.cover,
                            width: 40,
                            height: 40,
                          )
                        : Image.memory(
                            profile.userAvatar!,
                            gaplessPlayback: true,
                            fit: BoxFit.cover,
                            width: 40,
                            height: 40,
                          ),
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

  /// Greeting-card placeholder shown during the first load. Same box as the
  /// real card (radius 16, padding 20, 60px avatar on the right).
  Widget _buildWelcomeSkeleton(bool isDark) {
    return SizedBox(
      width: double.infinity,
      child: ShimmerLoading.layered(
        isDark: isDark,
        radius: 16,
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerLoading.box(width: 170, height: 20),
                  const SizedBox(height: 8),
                  ShimmerLoading.box(height: 14),
                  const SizedBox(height: 6),
                  ShimmerLoading.box(width: 120, height: 14),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ShimmerLoading.circle(size: 60),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcomeHeader(bool isDark) {
    return Consumer<ProfileProvider>(
      builder: (context, profile, _) {
        final bool isSvg =
            profile.userAvatar != null &&
            utf8
                .decode(profile.userAvatar!, allowMalformed: true)
                .contains('<svg');
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                AppTheme.primaryColor,
                AppTheme.primaryColor.withValues(alpha: 0.9),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello, ${profile.userData?['name'] ?? 'User'}!',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        height: 1.2,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.visible,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Track your progress and tasks here.',
                      style: TextStyle(
                        fontSize: 14,
                        letterSpacing: 0,
                        fontWeight: FontWeight.w400,
                        height: 1.3,
                        color: isDark
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.9),
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.visible,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.3),
                    width: 2,
                  ),
                ),
                child: ClipOval(
                  child: profile.userAvatar != null
                      ? (isSvg
                            ? SvgPicture.memory(
                                profile.userAvatar!,
                                fit: BoxFit.cover,
                              )
                            : Image.memory(
                                profile.userAvatar!,
                                gaplessPlayback: true,
                                fit: BoxFit.cover,
                              ))
                      : Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: HugeIcon(
                            icon: HugeIcons.strokeRoundedUser,
                            size: 30,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSummaryStats(
    TimesheetProvider provider,
    ProjectProvider projectProvider,
    bool isDark,
  ) {
    // Same number as Odoo's "All Tasks" menu with its "Open" filter (counted
    // server-side, so it includes tasks without a project). Until that count
    // arrives, fall back to summing the loaded projects' open tasks.
    final totalOpenTasks = projectProvider.openTasksLoaded
        ? projectProvider.openTasksCount
        : projectProvider.projects.fold<int>(
            0,
            (sum, p) => sum + p.openTaskCount,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          'Project Overview',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 6),
        _buildRunningTimer(provider, isDark),
        const SizedBox(height: 15),
        MediaQuery.removePadding(
          context: context,
          removeTop: true,
          child: GridView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              // Design spec is 175 × 151 → ratio 175/151 ≈ 1.16. Width and
              // height are layout-driven (GridView splits the viewport), so
              // we match the ratio rather than hardcoding pixels.
              childAspectRatio: 175 / 151,
            ),
            children: [
              _buildStatCard(
                'Total Projects',
                'Projects you are working on',
                projectProvider.unfilteredTotalCount.toString(),
                HugeIcons.strokeRoundedFolder02,
                const Color(0xFF3B82F6),
                isDark,
              ),
              _buildStatCard(
                'Open Tasks',
                'Tasks waiting to be completed',
                totalOpenTasks.toString(),
                HugeIcons.strokeRoundedTask01,
                const Color(0xFFF97316),
                isDark,
              ),
              _buildStatCard(
                'Today',
                'Time logged today',
                TimesheetModel.formatHours(provider.todayHours),
                HugeIcons.strokeRoundedClock01,
                const Color(0xFF8B5CF6),
                isDark,
                status: 'Live',
                statusColor: Colors.green,
              ),
              _buildStatCard(
                'Weekly',
                'Total hours this week',
                TimesheetModel.formatHours(provider.weeklyHours),
                HugeIcons.strokeRoundedCalendar03,
                const Color(0xFF10B981),
                isDark,
                status: 'Live',
                statusColor: Colors.green,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(
    String label,
    String subtitle,
    String value,
    dynamic icon,
    Color color,
    bool isDark, {
    String? status,
    Color? statusColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        // Background #FFFFFF (light) — matches the design spec; dark theme
        // keeps the grey[850] surface so the card stays visible.
        color: isDark ? Colors.grey[850] : Colors.white,
        // Radius from the design spec: 12px.
        borderRadius: BorderRadius.circular(12),
        // Shadow from the design spec: #000000 at 4% opacity, offset (3, 11),
        // blur 8.5, spread -3. Dark theme uses a slightly stronger black so
        // the card lifts against the dark surface.
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.30)
                : Colors.black.withValues(alpha: 0.04),
            offset: const Offset(3, 11),
            blurRadius: 8.5,
            spreadRadius: -3,
          ),
        ],
      ),
      child: Stack(
        children: [
          // Item 1: extra bottom padding so the subtitle has breathing room
          // and doesn't sit flush with the card edge.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // A short card (small screen, large text) has no
                        // room for a two-line caption under a two-line
                        // label.
                        final roomy = constraints.maxHeight >= 120;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              value,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : Colors.black87,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            const SizedBox(height: 4),
                            Flexible(
                              child: Text(
                                label,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.grey[300]
                                      : Colors.grey[700],
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: 2,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Flexible(
                              child: Text(
                                subtitle,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.grey[400]
                                      : Colors.grey[600],
                                ),
                                overflow: TextOverflow.ellipsis,
                                maxLines: roomy ? 2 : 1,
                              ),
                            ),
                            // Item 1: trailing breathing space below the
                            // subtext so the card never feels cramped at the
                            // bottom.
                            if (roomy) const SizedBox(height: 4),
                          ],
                        );
                      },
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? color.withValues(alpha: 0.15)
                          : color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: HugeIcon(
                      icon: icon,
                      color: isDark ? color.withValues(alpha: 0.9) : color,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Optional status pill in the top-right corner (mirrors the "Paid"
          // badge style in the reference design). Used to indicate live /
          // real-time data on the time-tracking cards.
          if (status != null)
            Positioned(
              top: 10,
              right: 10,
              child: _buildStatusBadge(
                status,
                statusColor ?? Colors.green,
                isDark,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String label, Color color, bool isDark) {
    // Spec (Figma): Manrope 700 · 11px · line-height 16.5 · letter-spacing 0
    // · text color #22C55E · light translucent fill · no border. Frame is
    // 24×17 so the surrounding padding is intentionally tight.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: GoogleFonts.manrope(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          height: 16.5 / 11,
          letterSpacing: 0,
          color: isDark ? color.withValues(alpha: 0.95) : color,
        ),
      ),
    );
  }


  void _showDiscardConfirmation(TimesheetProvider provider) {
    showDiscardTimerDialog(context, provider);
  }

  Widget _buildRunningTimer(TimesheetProvider provider, bool isDark) {
    if (!provider.isTimerRunning &&
        !provider.isPaused &&
        provider.currentDuration == Duration.zero) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: TimerContainer(
        projectName: provider.activeProjectName ?? 'Active Timer',
        taskName: provider.activeTaskName,
        elapsed: provider.currentDuration,
        isRunning: provider.isTimerRunning,
        isPaused: provider.isPaused,
        locationAddress: provider.startLocationAddress,
        isDark: isDark,
        onTogglePlayPause: () {
          if (provider.isPaused) {
            provider.resumeTimer();
          } else {
            provider.pauseTimer();
          }
        },
        onDiscard: () => _showDiscardConfirmation(provider),
        onSave: () => showTimerStopDialog(context, provider),
      ),
    );
  }

  Widget _buildQuickStartActions(TimesheetProvider provider, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          'Work Management',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 12),
        // ── Start Timer card ─────────────────────────────────────────────
        GestureDetector(
          onTap: _showStartTimerSheet,
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 80),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[850] : Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black26
                      : Colors.black.withValues(alpha: 0.05),
                  blurRadius: 16,
                  spreadRadius: 2,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isDark
                        ? ColorConstants.primaryRed.withValues(alpha: 0.6)
                        : ColorConstants.primaryRed.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedPlay,
                      size: 24,
                      color: isDark ? Colors.white : ColorConstants.primaryRed,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Start Timer',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Start tracking time for your current project or task',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        softWrap: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        GestureDetector(
          onTap: () {
            Provider.of<MainNavigationProvider>(
              context,
              listen: false,
            ).setIndex(3);
          },
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 80),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[850] : Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black26
                      : Colors.black.withValues(alpha: 0.05),
                  blurRadius: 16,
                  spreadRadius: 2,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Color(0xFFF5A623).withValues(alpha: 0.6)
                        : Color(0xFFF5A623).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedTaskAdd01,
                      size: 24,
                      color: isDark ? Colors.white : Color(0xFFF5A623),
                    ),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Log Hours',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Manually record hours you worked earlier',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        softWrap: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        GestureDetector(
          onTap: () {
            Provider.of<MainNavigationProvider>(
              context,
              listen: false,
            ).setIndex(2);
          },
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 80),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[850] : Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black26
                      : Colors.black.withValues(alpha: 0.05),
                  blurRadius: 16,
                  spreadRadius: 2,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isDark
                        ? Color(0xFF4A90E2).withValues(alpha: 0.6)
                        : Color(0xFF4A90E2).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8.0),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedTask01,
                      size: 24,
                      color: isDark ? Colors.white : Color(0xFF4A90E2),
                    ),
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'View Tasks',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'View and manage all your assigned tasks',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        softWrap: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // GestureDetector(
        //   onTap: () => _showTimeOverviewSheet(provider, isDark),
        //   child: Container(
        //     constraints: const BoxConstraints(minHeight: 80),
        //     margin: const EdgeInsets.only(bottom: 12),
        //     padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        //     decoration: BoxDecoration(
        //       color: isDark ? Colors.grey[850] : Colors.white,
        //       borderRadius: BorderRadius.circular(12),
        //       boxShadow: [
        //         BoxShadow(
        //           color: isDark
        //               ? Colors.black26
        //               : Colors.black.withValues(alpha: 0.05),
        //           blurRadius: 16,
        //           spreadRadius: 2,
        //           offset: const Offset(0, 6),
        //         ),
        //       ],
        //     ),
        //     // child: Row(
        //     //   children: [
        //     //     Container(
        //     //       width: 40,
        //     //       height: 40,
        //     //       decoration: BoxDecoration(
        //     //         color: isDark
        //     //             ? const Color(0xFF9B51E0).withValues(alpha: 0.6)
        //     //             : const Color(0xFF9B51E0).withValues(alpha: 0.1),
        //     //         borderRadius: BorderRadius.circular(12),
        //     //       ),
        //     //       child: Padding(
        //     //         padding: const EdgeInsets.all(8.0),
        //     //         child: HugeIcon(
        //     //           icon: HugeIcons.strokeRoundedClock01,
        //     //           size: 24,
        //     //           color: isDark ? Colors.white : const Color(0xFF9B51E0),
        //     //         ),
        //     //       ),
        //     //     ),
        //     //     const SizedBox(width: 12),
        //     //     Expanded(
        //     //       child: Column(
        //     //         crossAxisAlignment: CrossAxisAlignment.start,
        //     //         children: [
        //     //           Text(
        //     //             'Time Overview',
        //     //             style: TextStyle(
        //     //               fontSize: 14,
        //     //               fontWeight: FontWeight.bold,
        //     //               color: isDark ? Colors.white : Colors.black87,
        //     //             ),
        //     //             maxLines: 1,
        //     //             overflow: TextOverflow.ellipsis,
        //     //           ),
        //     //           const SizedBox(height: 4),
        //     //           Text(
        //     //             'See time logged today, this week and month',
        //     //             style: TextStyle(
        //     //               fontSize: 12,
        //     //               color: isDark ? Colors.grey[400] : Colors.grey[600],
        //     //             ),
        //     //             maxLines: 2,
        //     //             overflow: TextOverflow.ellipsis,
        //     //             softWrap: true,
        //     //           ),
        //     //         ],
        //     //       ),
        //     //     ),
        //     //     Icon(
        //     //       Icons.chevron_right_rounded,
        //     //       color: isDark ? Colors.grey[500] : Colors.grey[400],
        //     //     ),
        //     //   ],
        //     // ),
        //   ),
        // ),
      ],
    );
  }


  Widget _buildWeeklyHoursChart(TimesheetProvider provider, bool isDark) {
    final weeklyBreakdown = provider
        .getDailyBreakdown(days: 7)
        .reversed
        .toList();
    final maxHours = weeklyBreakdown.fold(
      0.0,
      (m, d) => (d['hours'] as double) > m ? d['hours'] as double : m,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Text(
          'Summary',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[850] : Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Weekly Performance',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 150,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: weeklyBreakdown.map((day) {
                      final double hours = day['hours'];
                      final double barHeight = maxHours > 0
                          ? ((hours / maxHours) * 100).clamp(0.0, 100.0)
                          : 0.0;
                      final bool isToday =
                          DateFormat('yyyy-MM-dd').format(day['date']) ==
                          DateFormat('yyyy-MM-dd').format(DateTime.now());

                      return Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Stack(
                              alignment: Alignment.bottomCenter,
                              children: [
                                Container(
                                  width: 26,
                                  height: 100,
                                  color: isDark
                                      ? Colors.grey[800]
                                      : Colors.grey[100],
                                ),
                                if (barHeight > 0)
                                  Container(
                                    width: 26,
                                    height: barHeight,
                                    decoration: const BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [
                                          ColorConstants.primaryRed,
                                          Color(0xFFD44B6E),
                                        ],
                                        begin: Alignment.bottomCenter,
                                        end: Alignment.topCenter,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            day['dayLabel'].toString().substring(0, 3),
                            style: GoogleFonts.montserrat(
                              fontSize: 10,
                              color: isToday
                                  ? ColorConstants.primaryRed
                                  : Colors.grey,
                              fontWeight: isToday
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAssignedTasks(TaskProvider provider, bool isDark) {
    final tasks = provider.dashboardTasks.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Assigned Tasks',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            // Item 3: borderless, underlined "View All" link in primary
            // colour — matches the link styling we want on the dashboard.
            if (tasks.isNotEmpty)
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => Provider.of<MainNavigationProvider>(
                  context,
                  listen: false,
                ).setIndex(2),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Text(
                    'View All',
                    style: TextStyle(
                      color: AppTheme.primaryColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (provider.isDashboardTasksLoading)
          ShimmerLoading(
            isDark: isDark,
            child: Column(
              children: List.generate(
                3,
                (_) => ShimmerLoading.dashboardCard(
                  trailing: ShimmerLoading.box(
                    width: 32,
                    height: 32,
                    radius: 16,
                  ),
                ),
              ),
            ),
          )
        else if (tasks.isEmpty)
          _buildEmptyState(
            'No assigned tasks',
            HugeIcons.strokeRoundedTask01,
            isDark,
          )
        else
          MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: tasks.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final task = tasks[index];
                return _buildTaskItem(task, isDark);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildTaskItem(TaskModel task, bool isDark) {
    return InkWell(
      onTap: () {
        final taskProvider = context.read<TaskProvider>();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => ProjectTaskDetailScreen(task: task),
          ),
        ).then((_) {
          taskProvider.fetchDashboardTasks(forceRefresh: true);
        });
      },
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[850] : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ColorConstants.primaryRed.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const HugeIcon(
                icon: HugeIcons.strokeRoundedTask02,
                color: ColorConstants.primaryRed,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    task.projectName ?? 'Global',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            if (task.dateDeadline != null)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    DateFormat('MMM dd').format(task.dateDeadline!),
                    style: const TextStyle(
                      color: Colors.orange,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            Consumer<TimesheetProvider>(
              builder: (context, tsProvider, _) {
                final isThisTask = tsProvider.activeTaskId == task.id;
                final isRunning = tsProvider.isTimerRunning && isThisTask;
                final isPaused = tsProvider.isPaused && isThisTask;
                final isActive = isRunning || isPaused;
                final hasProject = task.projectId != null && task.projectId! > 0;

                String fmtDuration(Duration d) {
                  final h = d.inHours;
                  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
                  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
                  return h > 0 ? '$h:$m:$s' : '$m:$s';
                }

                return GestureDetector(
                  onTap: !hasProject ? null : () {
                    if (isRunning) {
                      tsProvider.pauseTimer();
                      return;
                    }
                    if (isPaused) {
                      tsProvider.resumeTimer();
                      return;
                    }
                    void startThis() {
                      tsProvider.startTimer(
                        projectId: task.projectId!,
                        projectName: task.projectName,
                        taskId: task.id,
                        taskName: task.name,
                      );
                    }
                    if (tsProvider.isTimerActive && tsProvider.activeTaskId != task.id) {
                      showTimerSwitchSaveDialog(
                        context,
                        tsProvider,
                        previousTaskName: tsProvider.activeTaskName,
                        newTaskName: task.name,
                        onSaved: startThis,
                      );
                    } else {
                      startThis();
                    }
                  },
                  child: BlinkingWidget(
                    blinking: false,
                    child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isRunning
                            ? Icons.pause_circle_filled
                            : Icons.play_circle_fill,
                        color: !hasProject
                            ? Colors.grey
                            : isRunning
                                ? ColorConstants.primaryRed
                                : isPaused
                                    ? Colors.orange
                                    : ColorConstants.primaryRed,
                        size: 32,
                      ),
                      if (isActive) ...[
                        const SizedBox(height: 2),
                        Text(
                          fmtDuration(tsProvider.currentDuration),
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            color: isRunning ? ColorConstants.primaryRed : Colors.orange,
                            height: 1,
                          ),
                        ),
                      ],
                    ],
                  ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTodayTimesheet(TimesheetProvider provider, bool isDark) {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final todayEntries = provider.dashboardTimesheets
        .where((ts) => DateFormat('yyyy-MM-dd').format(ts.date) == today)
        .take(5)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              "Today's Timesheet",
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            // Item 3: same borderless underlined "View All" pattern.
            if (todayEntries.isNotEmpty)
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => Provider.of<MainNavigationProvider>(
                  context,
                  listen: false,
                ).setIndex(3),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Text(
                    'View All',
                    style: TextStyle(
                      color: AppTheme.primaryColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (provider.isDashboardTimesheetsLoading)
          ShimmerLoading(
            isDark: isDark,
            child: Column(
              children: List.generate(
                3,
                (_) => ShimmerLoading.dashboardCard(
                  trailing: ShimmerLoading.box(width: 34, height: 14),
                ),
              ),
            ),
          )
        else if (todayEntries.isEmpty)
          _buildEmptyState(
            "No logs today",
            HugeIcons.strokeRoundedClock01,
            isDark,
          )
        else
          MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: todayEntries.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final ts = todayEntries[index];
                return _buildTimesheetItem(ts, isDark);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildTimesheetItem(TimesheetModel ts, bool isDark) {
    return InkWell(
      onTap: () {
        final tsProvider = context.read<TimesheetProvider>();
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => TimesheetDetailScreen(timesheet: ts),
          ),
        ).then((_) {
          tsProvider.fetchDashboardTimesheets(forceRefresh: true);
        });
      },
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[850] : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFF8B5CF6).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const HugeIcon(
                icon: HugeIcons.strokeRoundedClock01,
                color: Color(0xFF8B5CF6),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ts.taskName?.isNotEmpty == true ? ts.taskName! : ts.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    ts.projectName ?? 'General',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            Text(
              TimesheetModel.formatHours(ts.unitAmount),
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: ColorConstants.primaryRed,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(String message, dynamic icon, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          HugeIcon(icon: icon, color: Colors.grey[300]!, size: 48),
          const SizedBox(height: 16),
          Text(
            message,
            style: GoogleFonts.montserrat(
              color: Colors.grey[500],
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Reusable tile for the Start Timer project/task picker ────────────────────

/// Tappable project or task row in the dashboard's start-timer picker sheet.
class _DashTimerTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool isDark;
  final VoidCallback onTap;

  const _DashTimerTile({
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
            color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.grey[50],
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
