import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/widgets/mobo_button.dart';
import '../../../../features/project/model/task_model.dart';
import '../../../../features/project/provider/task_provider.dart';
import '../snackbars/custom_snackbar.dart';

/// Shows the standard "Delete Task?" confirmation dialog and, if confirmed,
/// deletes [task] via the [TaskProvider] in scope — surfacing the correct
/// success/archived/error snackbar for the result.
///
/// Single source of truth for this flow: it was previously copy-pasted
/// across `task_kanban_screen.dart`, `task_list_screen.dart`, and
/// `project_task_list_screen.dart` with small, unintentional drift between
/// the copies (different snackbar wording, one using `showInfo` instead of
/// `showSuccess` for the archived case). Use this everywhere a task can be
/// deleted instead of re-implementing the dialog.
Future<void> confirmAndDeleteTask(BuildContext context, TaskModel task) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Delete Task?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'This will permanently delete "${task.name}". This action cannot be undone.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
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
                    label: 'Delete',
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

  if (confirmed != true || !context.mounted) return;

  final provider = context.read<TaskProvider>();
  final result = await provider.deleteTask(task.id);
  if (!context.mounted) return;

  switch (result) {
    case TaskProvider.taskDeleteUnlinked:
      CustomSnackbar.showSuccess(context, 'Task deleted');
      break;
    case TaskProvider.taskDeleteArchived:
      // Odoo blocked the unlink because of linked records (e.g. timesheet
      // entries) so we archived it instead, matching the web UI's
      // fallback. Use showSuccess so the green snackbar is clearly visible
      // — from the user's POV the task is gone either way.
      CustomSnackbar.showSuccess(
        context,
        'Task archived (linked timesheets prevent permanent delete)',
      );
      break;
    default:
      CustomSnackbar.showError(
        context,
        provider.errorMessage ?? 'Failed to delete task',
      );
  }
}
