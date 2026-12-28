import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import '../../../core/config/app_colors.dart' as AppTheme;
import '../model/task_model.dart';

/// List row for a task showing its name, project, assignee, creation date and state badge.
class TaskListTile extends StatelessWidget {
  final TaskModel task;
  /// Called when the tile is tapped.
  final VoidCallback onTap;
  /// Called when "Delete" is chosen from the action menu (shown only when [isAdmin] is true).
  final VoidCallback? onDelete;
  /// Whether to show the action menu with the delete option.
  final bool isAdmin;

  const TaskListTile({
    super.key,
    required this.task,
    required this.onTap,
    this.onDelete,
    this.isAdmin = false,
  });

  Color _getStatusColor(String? status) {
    switch (status) {
      case '01_in_progress':
        return Colors.blue; // #2196F3
      case '02_changes_requested':
        return Colors.orange; // #FF9800
      case '03_approved':
        return Colors.green; // #4CAF50
      case '1_done':
        return Colors.green; // #4CAF50
      case '1_canceled':
        return Colors.red; // #F44336
      case '04_waiting_normal':
        return Colors.orange; // #FF9800
      default:
        return Colors.grey; // #9E9E9E
    }
  }

  String _getStatusLabel(String? status) {
    switch (status) {
      case '01_in_progress':
        return 'In Progress';
      case '02_changes_requested':
        return 'Changes Requested';
      case '03_approved':
        return 'Approved';
      case '1_done':
        return 'Done';
      case '1_canceled':
        return 'Canceled';
      case '04_waiting_normal':
        return 'Waiting';
      default:
        return status ?? 'Unknown';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusColor = _getStatusColor(task.taskState);

    return InkWell(
      onTap: onTap,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: Container(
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
              color: const Color(0xFF000000).withValues(alpha: 0.05),
              offset: const Offset(0, 6),
              blurRadius: 16,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              // ── Title row ─────────────────────────────────────────────────
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      task.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  // Status badge — same style as project stage badge
                  if (task.taskState != null) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.15)
                            : statusColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _getStatusLabel(task.taskState),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isDark ? FontWeight.bold : FontWeight.w600,
                          color: isDark ? Colors.white : statusColor,
                          letterSpacing: 0.1,
                        ),
                      ),
                    ),
                  ],
                  // Action menu — constrained to 32×32 so it never inflates
                  // the row height beyond the badge's 27px natural height
                  if (isAdmin) ...[
                    const SizedBox(width: 4),
                    SizedBox(
                      width: 32,
                      height: 32,
                      child: PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        offset: const Offset(0, 36),
                        color: isDark ? Colors.grey[900] : Colors.white,
                        icon: Icon(
                          Icons.more_vert,
                          size: 20,
                          color:
                              isDark ? Colors.white54 : Colors.grey[600],
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 8,
                        onSelected: (value) {
                          if (value == 'delete') onDelete?.call();
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem<String>(
                            value: 'delete',
                            child: Row(
                              children: [
                                const HugeIcon(
                                  icon: HugeIcons.strokeRoundedDelete02,
                                  size: 20,
                                  color: Colors.red,
                                ),
                                const SizedBox(width: 12),
                                const Text(
                                  'Delete',
                                  style: TextStyle(
                                    color: Colors.red,
                                    fontWeight: FontWeight.w500,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              // ── Assignee name ─────────────────────────────────────────────
              if (task.userName != null && task.userName!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    task.userName!,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              // ── Project name ──────────────────────────────────────────────
              if (task.projectName != null && task.projectName!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    task.projectName!,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (task.createDate != null) ...[
                const SizedBox(height: 4),
                // ── Created Date row ────────────────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Created Date',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                    Text(
                      DateFormat('yyyy-MM-dd').format(task.createDate!),
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white60 : Colors.black54,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
              ]
            ],
          ),
        ),
      ),
    );
  }
}
