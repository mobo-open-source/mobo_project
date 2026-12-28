import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:mobo_project/core/shared/widgets/app_empty_state.dart';
import 'package:mobo_project/core/shared/widgets/dialogs/confirm_delete_task_dialog.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/widgets/custom_kanban_board.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:mobo_project/core/widgets/mobo_button.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import '../model/project_model.dart';
import '../model/task_model.dart';
import '../provider/task_provider.dart';
import '../widgets/task_kanban_tile.dart';
import '../widgets/task_list_tile.dart';
import 'project_task_detail_screen.dart';
import 'task_edit_screen.dart';

/// Screen showing the tasks of [project], with a kanban/list view toggle and
/// stage management.
class ProjectTaskListScreen extends StatefulWidget {
  /// Project whose tasks are shown.
  final ProjectModel project;

  const ProjectTaskListScreen({super.key, required this.project});

  @override
  State<ProjectTaskListScreen> createState() => _ProjectTaskListScreenState();
}

class _ProjectTaskListScreenState extends State<ProjectTaskListScreen> {
  bool _isKanbanView = true;
  List<Map<String, dynamic>> _stages = [];
  bool _isLoadingStages = true;

  @override
  void initState() {
    super.initState();
    _loadStages();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TaskProvider>().fetchTasks(widget.project.id);
    });
  }

  Future<void> _loadStages() async {
    final stages = await context.read<TaskProvider>().fetchStages(
      widget.project.id,
    );
    if (mounted) {
      setState(() {
        _stages = stages;
        _isLoadingStages = false;
      });
    }
  }

  /// Refreshes both stages and tasks together so that a task created on a
  /// previously-unknown stage will always be visible in the Kanban board.
  Future<void> _refreshAll() async {
    final provider = context.read<TaskProvider>();
    final stages = await provider.fetchStages(widget.project.id);
    if (mounted) {
      setState(() => _stages = stages);
    }
    if (context.mounted) {
      await provider.fetchTasks(widget.project.id, forceRefresh: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taskProvider = context.watch<TaskProvider>();

    return Scaffold(
      appBar: AppBar(
        leading: const MoboBackButton(),
        titleSpacing: 4,
        title: Text('${widget.project.displayName} - Tasks'),
        actions: [
          // PopupMenuButton<String?>(
          //   position: PopupMenuPosition.under,
          //   icon: const Icon(Icons.filter_list),
          //   onSelected: _onFilterChanged,
          //   itemBuilder: (context) => [
          //     const PopupMenuItem(value: null, child: Text('All Tasks')),
          //     const PopupMenuItem(value: 'my_tasks', child: Text('My Tasks')),
          //     const PopupMenuItem(value: 'overdue', child: Text('Overdue')),
          //     const PopupMenuItem(value: 'today', child: Text('Today')),
          //   ],
          // ),
          IconButton(
            padding: const EdgeInsets.only(left: 0, right: 12),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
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
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 50.0),
        child: FloatingActionButton(
          heroTag: 'fab_project_task_list',
          onPressed: () async {
            final result = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => TaskEditScreen(project: widget.project),
              ),
            );
            if (result == true && context.mounted) {
              await _refreshAll();
            }
          },
          backgroundColor: ColorConstants.primaryRed,
          child: const HugeIcon(
            icon: HugeIcons.strokeRoundedTaskAdd01,
            color: Colors.white,
            size: 28,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<TaskProvider>().fetchTasks(
          widget.project.id,
          forceRefresh: true,
        ),
        color: ColorConstants.primaryRed,
        child: _isKanbanView
            ? _buildKanbanView(taskProvider, isDark)
            : _buildBody(taskProvider, isDark),
      ),
    );
  }

  Widget _buildKanbanView(TaskProvider provider, bool isDark) {
    if ((provider.isLoading && provider.tasks.isEmpty) || _isLoadingStages) {
      return ShimmerLoading.kanbanBoard();
    }

    if (provider.tasks.isEmpty) {
      return const AppEmptyState(
        title: 'No tasks yet',
        subtitle: 'Add your first task to get started on this project.',
      );
    }

    return CustomKanbanBoard<TaskModel>(
      data: provider.tasks,
      stages: _stages,
      getStageName: (task) => task.stageName ?? 'Undefined',
      getStageId: (task) => task.stageId ?? 0,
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
              context.read<TaskProvider>().fetchTasks(
                widget.project.id,
                forceRefresh: true,
              );
            }
          });
        },
      ),
      onReorder: (task, newStageId, newStageName) {
        if (task.stageId == newStageId) return;

        // The provider applies an optimistic local update and rolls back on
        // failure, so we only refetch when the write fails — otherwise the
        // bulk refresh can race the server replica and snap the card back.
        context
            .read<TaskProvider>()
            .updateTask(task.id, {'stage_id': newStageId})
            .then((updatedTask) {
              if (context.mounted) {
                if (updatedTask == null) {
                  final provider = context.read<TaskProvider>();
                  final error =
                      provider.errorMessage ??
                      'Access Denied: You do not have permission to edit this task.';
                  final isAccessError = error.toLowerCase().contains('access');
                  CustomSnackbar.showError(
                    context,
                    isAccessError
                        ? 'Access Error: You cannot move this task.'
                        : error,
                  );
                  provider.fetchTasks(widget.project.id, forceRefresh: true);
                }
              }
            });
      },
      onAddStagePressed: _showAddStageDialog,
      onStageAction: (stageId, action) {
        final stage = _stages.firstWhere(
          (s) => s['id'] == stageId,
          orElse: () => {'id': stageId, 'name': 'Stage'},
        );
        final stageName = stage['name'] as String? ?? 'Stage';
        if (action == 'edit') {
          _showEditStageDialog(stageId, stageName);
        } else if (action == 'delete') {
          _showDeleteStageDialog(stageId, stageName);
        }
      },
      onRefresh: () => context.read<TaskProvider>().fetchTasks(
        widget.project.id,
        forceRefresh: true,
      ),
      isLoading: provider.isLoading,
    );
  }

  Future<void> _showEditStageDialog(int stageId, String currentName) async {
    final controller = TextEditingController(text: currentName);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 16),
              decoration: BoxDecoration(
                color: ColorConstants.primaryRed.withValues(alpha: 0.08),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Edit Stage',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(ctx, false),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedCancel01,
                      color: isDark ? Colors.white60 : Colors.black54,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Stage Name *',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.grey[400] : Colors.grey[700],
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: ColorConstants.primaryRed,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(
                          color: ColorConstants.primaryRed,
                          width: 1.5,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Row(
                children: [
                  Expanded(
                    child: MoboButton.secondary(
                      label: 'Cancel',
                      onPressed: () => Navigator.pop(ctx, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MoboButton.primary(
                      label: 'Update Stage',
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    final newName = controller.text.trim();
    if (newName.isEmpty || newName == currentName) return;

    final ok = await context.read<TaskProvider>().updateTaskStage(
      stageId,
      newName,
    );
    if (!mounted) return;
    if (ok) {
      setState(() {
        final idx = _stages.indexWhere((s) => s['id'] == stageId);
        if (idx != -1) _stages[idx] = {'id': stageId, 'name': newName};
      });
      CustomSnackbar.showSuccess(context, 'Stage renamed to "$newName"');
    } else {
      CustomSnackbar.showError(
        context,
        context.read<TaskProvider>().errorMessage ?? 'Failed to update stage',
      );
    }
  }

  Future<void> _showDeleteStageDialog(int stageId, String stageName) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Delete Stage',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Are you sure you want to delete the stage:',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.grey[400] : Colors.grey[700],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedTag01,
                    size: 18,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    stageName,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.orange.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const HugeIcon(
                      icon: HugeIcons.strokeRoundedInformationCircle,
                      color: Colors.orange,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This action cannot be undone. The stage will be permanently deleted from your project pipeline.',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.orange[800],
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: MoboButton.secondary(
                      label: 'Cancel',
                      onPressed: () => Navigator.pop(ctx, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MoboButton.primary(
                      label: 'Delete Stage',
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    final ok = await context.read<TaskProvider>().deleteTaskStage(stageId);
    if (!mounted) return;
    final errorMsg = ok
        ? null
        : (context.read<TaskProvider>().errorMessage ??
              'Failed to delete stage');
    if (ok) {
      await _refreshAll();
      if (!mounted) return;
      CustomSnackbar.showSuccess(context, 'Stage "$stageName" deleted');
    } else {
      CustomSnackbar.showError(context, errorMsg!);
    }
  }

  Future<void> _showAddStageDialog() async {
    final controller = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final stageName = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Add Stage'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: 'Stage name',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text(
              'Add',
              style: TextStyle(color: ColorConstants.primaryRed),
            ),
          ),
        ],
      ),
    );

    if (stageName == null || stageName.isEmpty || !mounted) return;

    final provider = context.read<TaskProvider>();
    final newId = await provider.createTaskStage(
      projectId: widget.project.id,
      name: stageName,
    );
    if (!mounted) return;

    if (newId != null) {
      // Reload stages and tasks so the new column shows up immediately.
      await _refreshAll();
      if (mounted) {
        CustomSnackbar.showSuccess(context, 'Stage "$stageName" added');
      }
    } else {
      if (!mounted) return;
      CustomSnackbar.showError(
        context,
        provider.errorMessage ?? 'Failed to add stage',
      );
    }
  }

  void _addNewTask(int stageId) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            TaskEditScreen(project: widget.project, initialStageId: stageId),
      ),
    );
    if (result == true && mounted) {
      await _refreshAll();
    }
  }

  Future<void> _confirmAndDeleteTask(TaskModel task) =>
      confirmAndDeleteTask(context, task);

  Widget _buildBody(TaskProvider provider, bool isDark) {
    if (provider.isLoading && provider.tasks.isEmpty) {
      return _buildShimmer(isDark);
    }

    if (provider.errorMessage != null && provider.tasks.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const HugeIcon(
                icon: HugeIcons.strokeRoundedAlert01,
                size: 48,
                color: Colors.red,
              ),
              const SizedBox(height: 16),
              Text(provider.errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () =>
                    provider.fetchTasks(widget.project.id, forceRefresh: true),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (provider.tasks.isEmpty) {
      return const AppEmptyState(
        title: 'No tasks yet',
        subtitle: 'Add your first task to get started on this project.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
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
                context.read<TaskProvider>().fetchTasks(
                  widget.project.id,
                  forceRefresh: true,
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
        padding: const EdgeInsets.all(16),
        itemCount: 6,
        itemBuilder: (_, i) =>
            ShimmerLoading.taskListCard(isDark: isDark, index: i),
      ),
    );
  }
}
