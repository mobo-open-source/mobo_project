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
import 'package:mobo_project/features/project/provider/project_provider.dart';
import 'package:mobo_project/features/project/provider/task_provider.dart';
import 'package:mobo_project/features/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import '../providers/main_navigation_provider.dart';

/// Main scaffold with a snake-style bottom navigation bar over the Dashboard,
/// Projects, Tasks and Timesheets screens, driven by [MainNavigationProvider].
/// Tapping the active tab force-refreshes that tab's data; back returns to the
/// Dashboard first.
class BottomNavig extends StatelessWidget {
  const BottomNavig({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navProvider = context.watch<MainNavigationProvider>();
    final List<Widget> screens = [
      const DashboardScreen(),
      const ProjectListScreen(),
      const TaskListScreen(),
      const TimesheetListScreen(),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (navProvider.selectedIndex != 0) {
          navProvider.setIndex(0);
        }
      },
      child: Scaffold(
        body: screens[navProvider.selectedIndex],
        bottomNavigationBar: SnakeNavigationBar.color(
          backgroundColor: isDark ? ColorConstants.grey900 : ColorConstants.mainWhite,
          unselectedItemColor: isDark ? ColorConstants.mainGrey : Colors.black,
          selectedItemColor: ColorConstants.primaryRed,
          snakeViewColor: ColorConstants.primaryRed,
          showSelectedLabels: true,
          currentIndex: navProvider.selectedIndex,
          showUnselectedLabels: true,
          onTap: (index) {
            if (navProvider.selectedIndex == index) {
              // Same tab tapped — refresh the active page's data directly.
              switch (index) {
                case 0:
                  context.read<TaskProvider>().fetchDashboardTasks(forceRefresh: true);
                  context.read<TimesheetProvider>().fetchDashboardTimesheets(forceRefresh: true);
                  context.read<ProjectProvider>().fetchProjects(forceRefresh: true);
                  context.read<ProfileProvider>().fetchUserProfile(forceRefresh: true);
                  break;
                case 1:
                  context.read<ProjectProvider>().fetchProjects(forceRefresh: true);
                  break;
                case 2:
                  final taskProvider = context.read<TaskProvider>();
                  taskProvider.fetchAllTasks(
                    forceRefresh: true,
                    quickFilter: taskProvider.lastQuickFilter,
                  );
                  break;
                case 3:
                  context.read<TimesheetProvider>().fetchTimesheets(forceRefresh: true);
                  break;
              }
            } else {
              navProvider.setIndex(index);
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
      ),
    );
  }
}
