import 'package:mobo_project/core/shared/widgets/forms/mobo_priority_field.dart';
import 'package:flutter/material.dart';
import '../model/task_model.dart';
import 'package:provider/provider.dart';
import '../../timesheet/provider/timesheet_provider.dart';
import '../../timesheet/widgets/timer_save_dialog.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/utils/color_constants.dart';



/// Card for a task in the task kanban board, showing its name, priority,
/// project, tags and assignee, plus a timer button driven by the timesheet provider.
class TaskKanbanTile extends StatelessWidget {
  final TaskModel task;
  /// Called when the card is tapped.
  final VoidCallback? onTap;
  /// Called when "Delete" is chosen from the action menu (shown only when [isAdmin] is true).
  final VoidCallback? onDelete;
  /// Whether to show the action menu with the delete option.
  final bool isAdmin;

  const TaskKanbanTile({
    super.key,
    required this.task,
    this.onTap,
    this.onDelete,
    this.isAdmin = false,
  });

  static const List<Color> avatarColors = [
    Color(0xFFF44336),
    Color(0xFFE91E63),
    Color(0xFF9C27B0),
    Color(0xFF673AB7),
    Color(0xFF3F51B5),
    Color(0xFF2196F3),
    Color(0xFF03A9F4),
    Color(0xFF00BCD4),
    Color(0xFF009688),
    Color(0xFF4CAF50),
    Color(0xFF8BC34A),
    Color(0xFFCDDC39),
    Color(0xFFFFEB3B),
    Color(0xFFFFC107),
    Color(0xFFFF9800),
    Color(0xFFFF5722),
    Color(0xFF795548),
    Color(0xFF9E9E9E),
    Color(0xFF607D8B),
  ];

  @override
  Widget build(BuildContext context) {
    final int priority = task.priority;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF363636) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
            width: 1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Task name + timer icon + more menu
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      task.name,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Align(
                    alignment: Alignment.topRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildTimerIcon(context),
                        if (isAdmin) ...[
                          const SizedBox(width: 4),
                          SizedBox(
                            width: 28,
                            height: 28,
                            child: PopupMenuButton<String>(
                              offset: const Offset(0, 36),
                              color: isDark ? Colors.grey[900] : Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              elevation: 8,
                              padding: EdgeInsets.zero,
                              icon: HugeIcon(
                                icon: HugeIcons.strokeRoundedMoreVertical,
                                size: 20,
                                color: isDark ? Colors.white54 : Colors.grey[600]!,
                              ),
                              onSelected: (value) {
                                if (value == 'delete') onDelete?.call();
                              },
                              itemBuilder: (ctx) => [
                                PopupMenuItem<String>(
                                  value: 'delete',
                                  child: Row(
                                    children: [
                                      HugeIcon(icon: HugeIcons.strokeRoundedDelete02, size: 20, color: Colors.red),
                                      const SizedBox(width: 12),
                                      const Text('Delete', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w500, fontSize: 15)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),

              // Project name (Subtitle)
              if (task.projectName != null) ...[
                const SizedBox(height: 2),
                Text(
                  task.projectName!,
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: Colors.grey[600],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],

              // Tags
              if (task.tags.isNotEmpty) ...[
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4.0,
                  runSpacing: 2.0,
                  children: task.tags.map((tag) => _buildTag(context, tag)).toList(),
                ),
              ],

              const SizedBox(height: 6),

              // Bottom row: User avatar (left) + Priority stars (right)
              Row(
                children: [
                  if (task.userName != null) _buildAvatar(context, task.userName!, task.id),
                  const Spacer(),
                  // Priority stars
                  MoboPriorityField(
                    value: priority,
                    starSize: 18,
                    spacing: 0,
                    inactiveColor: Colors.grey[300]!,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(BuildContext context, String userName, int userId) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final firstLetter = userName.isNotEmpty ? userName[0].toUpperCase() : "?";
    final bgColor = avatarColors[userId % avatarColors.length];

    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: isDark ? Colors.grey[800]! : Colors.grey[100]!,
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Container(
          width: 22,
          height: 22,
          color: bgColor,
          alignment: Alignment.center,
          child: Text(
            firstLetter,
            style: const TextStyle(
              fontSize: 10,
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  static String _fmtDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  Widget _buildTimerIcon(BuildContext context) {
    return Consumer<TimesheetProvider>(
      builder: (context, tsProvider, _) {
        final isThisTask = tsProvider.activeTaskId == task.id;
        final isRunning = tsProvider.isTimerRunning && isThisTask;
        final isPaused = tsProvider.isPaused && isThisTask;
        final isActive = isRunning || isPaused;
        final iconColor = isRunning
            ? ColorConstants.primaryRed
            : isPaused
                ? Colors.orange
                : Colors.grey[400]!;

        return GestureDetector(
          onTap: () {
            if (isRunning) {
              tsProvider.pauseTimer();
              return;
            }
            if (isPaused) {
              tsProvider.resumeTimer();
              return;
            }
            if (task.projectId == null) return;
            void startThis() {
              tsProvider.startTimer(
                projectId: task.projectId!,
                taskId: task.id,
                projectName: task.projectName,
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              HugeIcon(
                icon: isRunning
                    ? HugeIcons.strokeRoundedPauseCircle
                    : HugeIcons.strokeRoundedPlayCircle,
                size: 20,
                color: iconColor,
              ),
              if (isActive) ...[
                const SizedBox(height: 2),
                Text(
                  _fmtDuration(tsProvider.currentDuration),
                  style: TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    color: iconColor,
                    height: 1,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }


  Widget _buildTag(BuildContext context, TaskTag tag) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
  }
}
