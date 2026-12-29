import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/shared/widgets/app_empty_state.dart';
import 'package:mobo_project/core/shared/widgets/dialogs/confirm_delete_task_dialog.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/widgets/custom_kanban_board.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:mobo_project/core/widgets/mobo_button.dart';
import '../provider/task_provider.dart';
import '../model/task_model.dart';
import '../widgets/task_kanban_tile.dart';
import '../widgets/task_list_tile.dart';
import 'project_task_detail_screen.dart';
import 'task_edit_screen.dart';

/// Screen showing the tasks of one project as a stage-based kanban board, with a
/// list view toggle and stage rename and delete actions.
class TaskKanbanScreen extends StatefulWidget {
  /// Id of the project whose tasks are shown.
  final int projectId;
  /// Project name shown in the app bar.
  final String projectName;

  const TaskKanbanScreen({super.key, required this.projectId, required this.projectName});

  @override
  State<TaskKanbanScreen> createState() => _TaskKanbanScreenState();
}

class _TaskKanbanScreenState extends State<TaskKanbanScreen> {
  List<Map<String, dynamic>> _stages = [];
  bool _isLoadingStages = true;
  bool _isKanbanView = true;

  @override
  void initState() {
    super.initState();
    _loadStages();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<TaskProvider>().fetchTasks(widget.projectId);
    });
  }

  Future<void> _loadStages() async {
    final stages = await context.read<TaskProvider>().fetchStages(widget.projectId);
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
    final stages = await provider.fetchStages(widget.projectId);
    if (mounted) {
      setState(() => _stages = stages);
    }
    if (context.mounted) {
      await provider.fetchTasks(widget.projectId, forceRefresh: true);
    }
  }


  Widget _buildEmptyState() {
    return const AppEmptyState(
      title: 'No Stages Defined',
      subtitle: 'This project has no stages yet.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_isLoadingStages) {
      return Scaffold(
        appBar: AppBar(
          leading: const MoboBackButton(),
          titleSpacing: 4,
          title: Text(
            widget.projectName,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black,
            ),
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
          ),
        ),
        body: _buildKanbanShimmer(isDark),
      );
    }

    final taskProvider = context.watch<TaskProvider>();

    return Scaffold(
      appBar: AppBar(
        leading: const MoboBackButton(),
        titleSpacing: 4,
        title: Text(
          widget.projectName,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        actions: [
          IconButton(
            onPressed: () => setState(() => _isKanbanView = !_isKanbanView),
            padding: const EdgeInsets.only(left: 0, right: 12),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            icon: Icon(
              _isKanbanView ? Icons.view_list : Icons.view_kanban_rounded,
              size: 24,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 55),
        child: FloatingActionButton(
          heroTag: 'fab_task_kanban',
          onPressed: () async {
            final result = await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => TaskEditScreen(
                  initialProjectId: widget.projectId,
                ),
              ),
            );
            if (result == true && mounted) await _refreshAll();
          },
          backgroundColor: ColorConstants.primaryRed,
          child: const HugeIcon(
            icon: HugeIcons.strokeRoundedTaskAdd01,
            color: Colors.white,
            size: 28,
          ),
        ),
      ),
      body: _isKanbanView
          ? (_stages.isEmpty
              ? _buildEmptyState()
              : CustomKanbanBoard<TaskModel>(
              data: taskProvider.tasks,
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
                      context.read<TaskProvider>().fetchTasks(widget.projectId, forceRefresh: true);
                    }
                  });
                },
              ),
              onReorder: (task, newStageId, newStageName) {
                final provider = context.read<TaskProvider>();
                provider.updateTask(task.id, {'stage_id': newStageId}).then((updatedTask) {
                  if (updatedTask != null) {
                    if (context.mounted) {
                      provider.fetchTasks(widget.projectId, forceRefresh: true);
                    }
                  } else {
                    if (context.mounted) {
                      CustomSnackbar.showError(
                        context,
                        provider.errorMessage ?? 'Failed to move task',
                      );
                      provider.fetchTasks(widget.projectId, forceRefresh: true);
                    }
                  }
                });
              },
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
              onRefresh: () => context.read<TaskProvider>().fetchTasks(widget.projectId, forceRefresh: true),
              isLoading: taskProvider.isLoading,
            ))
          : _buildListView(taskProvider, isDark),
    );
  }

  Widget _buildListView(TaskProvider taskProvider, bool isDark) {
    if (taskProvider.isLoading) {
      // Mirrors the real ListView below: padding:all:16, items = TaskListTile
      // (ShimmerLoading.taskListCard is built to match).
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
    if (taskProvider.tasks.isEmpty) return _buildEmptyState();
    return RefreshIndicator(
      color: ColorConstants.primaryRed,
      onRefresh: () => context.read<TaskProvider>().fetchTasks(widget.projectId, forceRefresh: true),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: taskProvider.tasks.length,
        itemBuilder: (context, index) {
          final task = taskProvider.tasks[index];
          return TaskListTile(
            task: task,
            isAdmin: context.read<ProfileProvider>().isProjectManager,
            onDelete: () => _confirmAndDeleteTask(task),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => ProjectTaskDetailScreen(task: task),
                ),
              ).then((_) {
                if (context.mounted) {
                  context.read<TaskProvider>().fetchTasks(widget.projectId, forceRefresh: true);
                }
              });
            },
          );
        },
      ),
    );
  }

  Widget _buildKanbanShimmer(bool isDark) {
    return ShimmerLoading.kanbanBoard();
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
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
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
                          borderSide:
                              const BorderSide(color: ColorConstants.primaryRed)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                              color: ColorConstants.primaryRed, width: 1.5)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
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

    final ok = await context.read<TaskProvider>().updateTaskStage(stageId, newName);
    if (!mounted) return;
    if (ok) {
      setState(() {
        final idx = _stages.indexWhere((s) => s['id'] == stageId);
        if (idx != -1) _stages[idx] = {'id': stageId, 'name': newName};
      });
      CustomSnackbar.showSuccess(context, 'Stage renamed to "$newName"');
    } else {
      CustomSnackbar.showError(context, context.read<TaskProvider>().errorMessage ?? 'Failed to update stage');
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
                  border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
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
    final errorMsg = ok ? null : (context.read<TaskProvider>().errorMessage ?? 'Failed to delete stage');
    if (ok) {
      await _refreshAll();
      if (!mounted) return;
      CustomSnackbar.showSuccess(context, 'Stage "$stageName" deleted');
    } else {
      CustomSnackbar.showError(context, errorMsg!);
    }
  }

  Future<void> _confirmAndDeleteTask(TaskModel task) =>
      confirmAndDeleteTask(context, task);

  void _addNewTask(int stageId) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => TaskEditScreen(
          initialProjectId: widget.projectId,
          initialStageId: stageId,
        ),
      ),
    );
    if (result == true && mounted) {
      await _refreshAll();
    }
  }
}

