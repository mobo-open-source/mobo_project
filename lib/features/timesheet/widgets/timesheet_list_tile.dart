import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import '../../../core/config/app_colors.dart' as AppTheme;
import '../model/timesheet_model.dart';
import '../provider/timesheet_provider.dart';

/// List card for one [TimesheetModel], showing the task (or project) name, duration, date and
/// sync/status state; pending offline entries are flagged.
class TimesheetListTile extends StatelessWidget {
  final TimesheetModel ts;
  final VoidCallback onTap;
  /// Called when delete is chosen from the action menu; the menu is shown only when [isAdmin] is true and this is set.
  final VoidCallback? onDelete;
  /// Whether the row-action menu may be shown.
  final bool isAdmin;

  const TimesheetListTile({
    super.key,
    required this.ts,
    required this.onTap,
    this.onDelete,
    this.isAdmin = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isPending = !ts.isSynced;
    final isReadOnly = ts.readonlyTimesheet;
    final showActionMenu = isAdmin && onDelete != null;

    // Use Task Name as primary title. Fallback to Project Name if Task Name is null.
    final title = ts.taskName != null && ts.taskName!.isNotEmpty
        ? ts.taskName!
        : (ts.projectName != null && ts.projectName!.isNotEmpty
            ? ts.projectName!
            : 'Work Entry');

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[850] : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? Colors.grey[850]!
                : Colors.grey[200]!,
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
        // Item 17: tighter card — reduced internal padding from 14→12 and
        // removed the redundant top SizedBox so the tile is shorter.
        // Item 20a: hours promoted to a primary-colour capsule on the top
        // row alongside the title, status indicators stay on the right.
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              // Title + hours badge (top-right) + optional pending badge
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryColor,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildHoursBadge(ts.unitAmount, isDark),
                  if (isPending) ...[
                    const SizedBox(width: 6),
                    _buildMiniBadge('PENDING', Colors.orange, isDark),
                  ],
                  if (showActionMenu) ...[
                    const SizedBox(width: 6),
                    _buildActionMenu(isDark),
                  ],
                ],
              ),
              if (ts.projectName != null && ts.projectName != title)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    ts.projectName!,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (ts.userName != null && ts.userName!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    ts.userName!,
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              const SizedBox(height: 4),
              // Created Date row — label + value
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
                    DateFormat('yyyy-MM-dd').format(ts.date),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
              if (TimesheetProvider.statusFieldSupported) ...[
                const SizedBox(height: 4),
                _buildInfoRow(
                  label: 'Status',
                  value: ts.statusLabel,
                  isDark: isDark,
                ),
              ],
              if (isReadOnly) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: _buildMiniBadge('LOCKED', Colors.grey, isDark),
                ),
              ],
              const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHoursBadge(double hours, bool isDark) {
    final formatted = TimesheetModel.formatHours(hours);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        // Same green as light mode; the tint is a bit stronger on dark so the
        // pill still reads against the dark card.
        color: Colors.green.withValues(alpha: isDark ? 0.22 : 0.10),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        formatted,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Colors.green,
          letterSpacing: 0.1,
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required String label,
    required String value,
    required bool isDark,
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            color: valueColor ?? (isDark ? Colors.white60 : Colors.black54),
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildMiniBadge(String label, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? color.withOpacity(0.2) : color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildActionMenu(bool isDark) {
    return SizedBox(
      width: 28,
      height: 28,
      child: PopupMenuButton<String>(
        padding: EdgeInsets.zero,
        color: isDark ? Colors.grey[900] : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        elevation: 8,
        offset: const Offset(0, 36),
        icon: Icon(
          Icons.more_vert,
          size: 20,
          color: isDark ? Colors.white70 : Colors.grey[600],
        ),
        onSelected: (value) {
          if (value == 'delete') {
            onDelete?.call();
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'delete',
            child: Row(
              children: [
                HugeIcon(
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
    );
  }
}
