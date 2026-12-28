import 'package:flutter/material.dart';
import 'package:flutter_snake_navigationbar/flutter_snake_navigationbar.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/features/dashboard/screens/dashboard_screen.dart';
import 'package:mobo_project/features/project/screens/project_list_screen.dart';
import 'package:mobo_project/features/project/screens/task_list_screen.dart';
import 'package:mobo_project/features/timesheet/screens/timesheet_list_screen.dart';
import '../core/providers/main_navigation_provider.dart';
import '../core/shared/widgets/global_network_banner.dart';
import '../features/project/provider/project_provider.dart';
import '../features/project/provider/task_provider.dart';
import '../features/timesheet/provider/timesheet_provider.dart';
import '../core/shared/widgets/dialogs/app_update_alert.dart';

/// Main scaffold with the snake-style bottom navigation bar, the network banner
/// and an [IndexedStack] of the Dashboard, Projects, Tasks and Timesheets screens
/// (kept alive between tab switches). Tapping the active tab refreshes it, and
/// the providers are refreshed when the app resumes. Note that
/// `core/screens/bottom_navigation_bar.dart` declares a different widget with the
/// same name.
class BottomNavig extends StatefulWidget {
  const BottomNavig({super.key});

  @override
  State<BottomNavig> createState() => _BottomNavigState();
}

class _BottomNavigState extends State<BottomNavig> with WidgetsBindingObserver {
  // ── LOCAL source of truth ──────────────────────────────────────────────────
  // This is the ONLY place we check for "same tab" in onTap. Using the
  // provider for this check is unreliable: SnakeNavigationBar is a
  // StatelessWidget that creates a fresh SelectionNotifier on every build, so
  // the captured navProvider reference in the onTap closure can be stale by
  // the time the gesture fires.  A local int field on `this` is always current.
  int _selectedIndex = 0;

  final List<Widget> _screens = const [
    DashboardScreen(),
    ProjectListScreen(),
    TaskListScreen(),
    TimesheetListScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Sync _selectedIndex when MainNavigationProvider changes externally
  // (e.g. dashboard "See All" buttons call navProvider.setIndex()).
  // No setState needed — didChangeDependencies already schedules a rebuild.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final providerIndex = context.read<MainNavigationProvider>().selectedIndex;
    if (_selectedIndex != providerIndex) {
      _selectedIndex = providerIndex;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      context.read<ProjectProvider>().refreshOnResume();
      context.read<TaskProvider>().refreshOnResume();
      context.read<TimesheetProvider>().refreshOnResume();
    }
  }

  // Re-fetches the active tab's data with shimmer feedback. showShimmer makes
  // the provider surface the shimmer placeholder even when cached data is
  // already on screen — so a same-tab tap always gives a visible refresh.
  void _refreshCurrentTab(int index) {
    switch (index) {
      case 0:
        // Dashboard task/timesheet cards already shimmer on their own loading
        // flags; the projects section refreshes silently in the background.
        context.read<TaskProvider>().fetchDashboardTasks(forceRefresh: true);
        context.read<TimesheetProvider>().fetchDashboardTimesheets(forceRefresh: true);
        context.read<ProjectProvider>().fetchProjects(forceRefresh: true);
        break;
      case 1:
        context.read<ProjectProvider>().fetchProjects(forceRefresh: true, showShimmer: true);
        break;
      case 2:
        final tp = context.read<TaskProvider>();
        tp.fetchAllTasks(
          forceRefresh: true,
          showShimmer: true,
          quickFilter: tp.lastQuickFilter,
        );
        break;
      case 3:
        context.read<TimesheetProvider>().fetchTimesheets(forceRefresh: true, showShimmer: true);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Watch the provider so didChangeDependencies fires when it changes
    // externally (e.g. dashboard navigation). Do not use its value directly
    // for same-tab detection — use _selectedIndex instead.
    context.watch<MainNavigationProvider>();

    // The update check sits on this screen: it is reached only after sign-in
    // and the app lock, so the dialog never covers either.
    return AppUpdateAlert(
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_selectedIndex != 0) {
            setState(() => _selectedIndex = 0);
            context.read<MainNavigationProvider>().setIndex(0);
          }
        },
        child: Scaffold(
          body: IndexedStack(
            index: _selectedIndex,
            children: _screens,
          ),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const GlobalNetworkBanner(),
              SnakeNavigationBar.color(
                backgroundColor: isDark ? ColorConstants.grey900 : ColorConstants.mainWhite,
                unselectedItemColor: isDark ? ColorConstants.mainGrey : Colors.black,
                selectedItemColor: ColorConstants.primaryRed,
                snakeViewColor: ColorConstants.primaryRed,
                showSelectedLabels: true,
                currentIndex: _selectedIndex,
                showUnselectedLabels: true,
                onTap: (value) {
                  if (_selectedIndex == value) {
                    // Same tab tapped — refresh the active page.
                    // Uses local _selectedIndex (never stale) not the provider.
                    _refreshCurrentTab(value);
                  } else {
                    setState(() => _selectedIndex = value);
                    context.read<MainNavigationProvider>().setIndex(value);
                  }
                },
                snakeShape: SnakeShape.indicator,
                height: 75,
                unselectedLabelStyle: GoogleFonts.montserrat(),
                items: const [
                  BottomNavigationBarItem(
                    icon: HugeIcon(icon: HugeIcons.strokeRoundedDashboardSquare01),
                    label: 'Dashboard',
                  ),
                  BottomNavigationBarItem(
                    icon: HugeIcon(icon: HugeIcons.strokeRoundedFolder01),
                    label: 'Projects',
                  ),
                  BottomNavigationBarItem(
                    icon: HugeIcon(icon: HugeIcons.strokeRoundedTask01),
                    label: 'Tasks',
                  ),
                  BottomNavigationBarItem(
                    icon: HugeIcon(icon: HugeIcons.strokeRoundedClock01),
                    label: 'Timesheets',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
