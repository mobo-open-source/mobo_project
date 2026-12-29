import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/shared/widgets/app_empty_state.dart';
import 'package:mobo_project/core/shared/widgets/app_error_state.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:mobo_project/features/company/widgets/company_selector_widget.dart';
import 'package:mobo_project/features/profile/pages/profile_screen.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/core/routing/page_transition.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import '../provider/task_provider.dart';
import '../widgets/task_list_tile.dart';
import 'project_task_detail_screen.dart';

/// Screen listing the current user's tasks (the `my_tasks` quick filter), with a
/// kanban/list view toggle, company selector and profile shortcut.
class MyTasksScreen extends StatefulWidget {
  const MyTasksScreen({super.key});

  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen> {
  bool _isKanbanView = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TaskProvider>().fetchAllTasks(quickFilter: 'my_tasks');
      context.read<ProfileProvider>().fetchUserProfile();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taskProvider = context.watch<TaskProvider>();

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 16,
        title: const Text(
          'My Tasks',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        actions: [
          CompanySelectorWidget(
            onCompanyChanged: () {
              context.read<TaskProvider>().fetchAllTasks(forceRefresh: true, quickFilter: 'my_tasks');
              context.read<ProfileProvider>().fetchUserProfile(forceRefresh: true);
            },
          ),
          IconButton(
            icon: Consumer<ProfileProvider>(
              builder: (context, profile, _) {
                if (profile.userAvatar != null) {
                  return CircleAvatar(
                    radius: 18,
                    backgroundImage: MemoryImage(profile.userAvatar!),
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
          IconButton(
            icon: Icon(
              _isKanbanView
                  ? Icons.view_list
                  : Icons.view_kanban_rounded,
              size: 24,
            ),
            onPressed: () {
              setState(() {
                _isKanbanView = !_isKanbanView;
              });
            },
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context
            .read<TaskProvider>()
            .fetchAllTasks(forceRefresh: true, quickFilter: 'my_tasks'),
        color: ColorConstants.primaryRed,
        child:  _buildBody(taskProvider, isDark),
      ),
    );
  }

  Widget _buildBody(TaskProvider provider, bool isDark) {
    if (provider.isLoading && provider.tasks.isEmpty) {
      return _buildShimmer(isDark);
    }

    if (provider.errorMessage != null && provider.tasks.isEmpty) {
      return AppErrorState(
        title: 'Failed to Load Tasks',
        subtitle: provider.errorMessage!,
        onRetry: () => provider.fetchAllTasks(forceRefresh: true, quickFilter: 'my_tasks'),
      );
    }

    if (provider.tasks.isEmpty) {
      return AppEmptyState(
        title: 'No Tasks',
        subtitle: 'No tasks are currently assigned to you.',
        onAction: () => provider.fetchAllTasks(forceRefresh: true, quickFilter: 'my_tasks'),
        actionLabel: 'Refresh',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: provider.tasks.length,
      itemBuilder: (context, index) {
        final task = provider.tasks[index];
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
                  quickFilter: 'my_tasks',
                );
              }
            });
          },
        );
      },
    );
  }

  Widget _buildShimmer(bool isDark) {
    return ShimmerLoading(
      isDark: isDark,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 6,
        itemBuilder: (_, i) =>
            ShimmerLoading.taskListCard(isDark: isDark, index: i),
      ),
    );
  }
}
