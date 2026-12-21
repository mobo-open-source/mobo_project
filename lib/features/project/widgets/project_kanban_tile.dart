import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import '../model/project_model.dart';

/// Card for a project in the project kanban board, showing its name, update
/// status, customer, task count, tags, manager and date.
class ProjectKanbanTile extends StatelessWidget {
  final ProjectModel project;
  /// Called when the card is tapped.
  final VoidCallback? onTap;
  /// Called when "Edit" is chosen from the card's menu; the menu is hidden when null.
  final VoidCallback? onEdit;

  const ProjectKanbanTile({super.key, required this.project, this.onTap, this.onEdit});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[850] : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.20 : 0.05),
              offset: const Offset(0, 6),
              blurRadius: 16,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Project name + status icon + more menu
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      project.displayName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  _buildStatusIcon(project.lastUpdateStatus, isDark),
                  if (onEdit != null)
                    SizedBox(
                      width: 28,
                      height: 28,
                      child: PopupMenuButton<String>(
                        color: isDark ? Colors.grey[900] : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 8,
                        icon: HugeIcon(
                          icon: HugeIcons.strokeRoundedMoreVertical,
                          size: 18,
                          color: isDark ? Colors.white54 : Colors.grey[600]!,
                        ),
                        padding: EdgeInsets.zero,
                        offset: const Offset(0, 36),
                        onSelected: (value) {
                          if (value == 'edit') onEdit!();
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem<String>(
                            value: 'edit',
                            height: 44,
                            child: Row(
                              children: [
                                HugeIcon(
                                  icon: HugeIcons.strokeRoundedPencilEdit02,
                                  size: 20,
                                  color: isDark ? Colors.white : Colors.black,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  'Edit',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w500,
                                    fontSize: 15,
                                    color: isDark ? Colors.white : Colors.black,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),

              // Partner/customer name
              if (project.partnerName != null) ...[
                Text(
                  project.partnerName!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: isDark ? Colors.white60 : Colors.grey[600],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
              ],

              // Total tasks
              Text(
                '${project.taskCount} Task${project.taskCount != 1 ? 's' : ''}',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : Colors.grey[700],
                ),
              ),

              // Tags
              if (project.tags.isNotEmpty) ...[
                const SizedBox(height: 2),
                Wrap(
                  spacing: 5.0,
                  runSpacing: 2.0,
                  children:
                      project.tags.map((tag) => _buildTag(context, tag)).toList(),
                ),
              ],

              const SizedBox(height: 2),

              // Bottom row: User avatar (left) + Creation date (right)
              Row(
                children: [
                  if (project.userName != null)
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                          width: 1.5,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: Container(
                            color: ColorConstants.primaryRed.withValues(alpha: 0.1),
                            alignment: Alignment.center,
                            child: Text(
                              project.userName![0].toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10,
                                color: ColorConstants.primaryRed,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  const Spacer(),
                  Builder(
                    builder: (context) {
                      final date = project.createDate ?? project.dateStart;
                      if (date == null) return const SizedBox.shrink();
                      return Text(
                        "${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}",
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white54 : Colors.grey[500],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }


  Widget _buildTag(BuildContext context, ProjectTag tag) {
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

  Widget _buildStatusIcon(String? status, bool isDark) {
    final defaultColor = isDark ? Colors.grey[600]! : Colors.grey[400]!;
    Widget iconWidget = HugeIcon(
      icon: HugeIcons.strokeRoundedCalendar03,
      size: 20,
      color: defaultColor,
    );
    if (status == 'on_track') {
      iconWidget = HugeIcon(
        icon: HugeIcons.strokeRoundedCheckmarkCircle01,
        size: 20,
        color: Colors.green,
      );
    } else if (status == 'at_risk') {
      iconWidget = HugeIcon(
        icon: HugeIcons.strokeRoundedAlarmClock,
        size: 20,
        color: Colors.orange,
      );
    } else if (status == 'off_track') {
      iconWidget = HugeIcon(
        icon: HugeIcons.strokeRoundedAlarmClock,
        size: 20,
        color: Colors.red,
      );
    } else if (status == 'on_hold') {
      iconWidget = HugeIcon(
        icon: HugeIcons.strokeRoundedPauseCircle,
        size: 20,
        color: Colors.teal,
      );
    } else if (status == 'done') {
      iconWidget = HugeIcon(
        icon: HugeIcons.strokeRoundedCheckmarkCircle01,
        size: 20,
        color: Colors.purple,
      );
    }
    return SizedBox(
      width: 28,
      height: 28,
      child: Center(child: iconWidget),
    );
  }
}
