import 'package:flutter/material.dart';
import 'package:mobo_project/core/config/app_colors.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:mobo_project/core/widgets/mobo_button.dart';
import 'package:provider/provider.dart';
import '../model/timesheet_model.dart';
import '../provider/timesheet_provider.dart';
import 'timesheet_entry_screen.dart';

/// Read-only detail view of one timesheet entry, with actions to edit or delete it.
class TimesheetDetailScreen extends StatefulWidget {
  final TimesheetModel timesheet;

  const TimesheetDetailScreen({super.key, required this.timesheet});

  @override
  State<TimesheetDetailScreen> createState() => _TimesheetDetailScreenState();
}

/// State for [TimesheetDetailScreen]; holds the displayed entry and the delete-in-progress flag.
class _TimesheetDetailScreenState extends State<TimesheetDetailScreen> {
  late TimesheetModel timesheet;
  bool _isLoading = true;
  bool _isDeleting = false;

  @override
  void initState() {
    super.initState();
    timesheet = widget.timesheet;
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _isLoading = false);
    });
  }

  Color _getStatusColor(TimesheetModel ts) {
    if (!ts.isSynced) return Colors.orange; // #FF9800
    if (ts.status == 'completed') return Colors.green; // #4CAF50
    return Colors.blue; // #2196F3
  }

  String _getStatusLabel(TimesheetModel ts) {
    if (!ts.isSynced) return 'Pending';
    return ts.statusLabel;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = Theme.of(context).scaffoldBackgroundColor;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        title: Text(
          'Timesheet Details',
          style: GoogleFonts.manrope(
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
        leading: const MoboBackButton(),
        actions: [
          if (_isDeleting)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            )
          else
          PopupMenuButton<String>(
            icon: Icon(
              Icons.more_vert,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
              size: 26,
            ),
            color: isDark ? Colors.grey[900] : Colors.white,
            elevation: 8,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            onSelected: (value) =>
                _handleMenuSelection(context, value, timesheet),
            itemBuilder: (context) => [
              if (!timesheet.readonlyTimesheet)
                PopupMenuItem<String>(
                  value: 'edit',
                  child: Row(
                    children: [
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedPencilEdit02,
                        size: 20,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Edit',
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                          fontWeight: FontWeight.w500,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!timesheet.readonlyTimesheet)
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
        ],
      ),
      body: _isLoading
          ? _buildShimmer(isDark)
          : SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTopSection(context, isDark),
                  const SizedBox(height: 24),
                  _buildDetailsSection(context, isDark),
                ],
              ),
            ),
    );
  }

  Widget _buildShimmer(bool isDark) {
    return ShimmerLoading(
      isDark: isDark,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top section card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Row 1: name (maxLines:2, fontSize:20) + hours badge
                  // (px:10 py:4, r:100, fontSize:12) + optional status/
                  // pending badge (px:9 py:4, r:12, fontSize:11).
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ShimmerLoading.box(height: 20),
                            const SizedBox(height: 4),
                            ShimmerLoading.box(width: 100, height: 20),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ShimmerLoading.box(width: 48, height: 22, radius: 100),
                      const SizedBox(width: 6),
                      ShimmerLoading.box(width: 60, height: 22, radius: 12),
                    ],
                  ),
                  const SizedBox(height: 6),
                  // Employee name: fontSize:14 → ~16px tall.
                  ShimmerLoading.box(width: 150, height: 16),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShimmerLoading.box(width: 40, height: 16),
                          const SizedBox(height: 8),
                          ShimmerLoading.box(width: 70, height: 19),
                        ],
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          ShimmerLoading.box(width: 40, height: 16),
                          const SizedBox(height: 8),
                          ShimmerLoading.box(width: 70, height: 19),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            // Details section card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerLoading.box(width: 160, height: 16),
                  const SizedBox(height: 16),
                  ...() {
                    final rowCount =
                        TimesheetProvider.statusFieldSupported ? 7 : 6;
                    return List.generate(
                      rowCount,
                      (i) => ShimmerLoading.detailRow(
                        bottomPadding: i == rowCount - 1 ? 0 : 16,
                      ),
                    );
                  }(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHoursBadge(double hours, bool isDark) {
    final formatted = TimesheetModel.formatHours(hours);
    const badgeBg = Color(0xFFDCFCE7);
    const badgeText = Color(0xFF22C55E);
    const badgeBgDark = Color(0xFF14532D);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? badgeBgDark : badgeBg,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        formatted,
        style: GoogleFonts.manrope(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isDark ? const Color(0xFF22C55E) : badgeText,
        ),
      ),
    );
  }

  Widget _buildTopSection(BuildContext context, bool isDark) {
    final name = timesheet.name.isEmpty
        ? 'Worked on ${timesheet.projectName ?? 'project'}'
        : timesheet.name;

    final employeeName = timesheet.userName ?? 'Unknown Employee';
    final statusColor = _getStatusColor(timesheet);
    final statusLabel = _getStatusLabel(timesheet);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black26
                : Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            spreadRadius: 2,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Description/name + status/hours badges
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  name,
                  style: GoogleFonts.manrope(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              _buildHoursBadge(timesheet.unitAmount, isDark),
              if (!timesheet.isSynced) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.15)
                        : Colors.orange.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Pending',
                    style: GoogleFonts.manrope(
                      color: isDark ? Colors.white : Colors.orange,
                      fontSize: 11,
                      fontWeight: isDark ? FontWeight.bold : FontWeight.w600,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
              ] else if (TimesheetProvider.statusFieldSupported) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.15)
                        : statusColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    statusLabel,
                    style: GoogleFonts.manrope(
                      color: isDark ? Colors.white : statusColor,
                      fontSize: 11,
                      fontWeight: isDark ? FontWeight.bold : FontWeight.w600,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),

          // Employee name
          Text(
            employeeName,
            style: GoogleFonts.manrope(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 16),

          // Row 2: Hours + Date
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hours',
                    style: GoogleFonts.manrope(
                      fontSize: 14,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    timesheet.formattedUnitAmount,
                    style: GoogleFonts.manrope(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Date',
                    style: GoogleFonts.manrope(
                      fontSize: 14,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    DateFormat('dd MMM yyyy').format(timesheet.date),
                    style: GoogleFonts.manrope(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsSection(BuildContext context, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black26
                : Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            spreadRadius: 2,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Timesheet Information',
            style: GoogleFonts.manrope(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 16),
          _buildDetailRow(
            HugeIcons.strokeRoundedFolder01,
            'Project',
            timesheet.projectName ?? 'N/A',
            isDark,
          ),
          _buildDetailRow(
            HugeIcons.strokeRoundedTask01,
            'Task',
            timesheet.taskName ?? 'N/A',
            isDark,
          ),
          _buildDetailRow(
            HugeIcons.strokeRoundedUserCircle,
            'Employee',
            timesheet.userName ?? 'N/A',
            isDark,
          ),
          _buildDetailRow(
            HugeIcons.strokeRoundedClock01,
            'Duration',
            timesheet.formattedUnitAmount,
            isDark,
          ),
          _buildDetailRow(
            HugeIcons.strokeRoundedCalendar03,
            'Date',
            DateFormat('dd MMM yyyy').format(timesheet.date),
            isDark,
          ),
          _buildDetailRow(
            HugeIcons.strokeRoundedNote02,
            'Description',
            timesheet.name.isNotEmpty ? timesheet.name : 'N/A',
            isDark,
            isLast: !TimesheetProvider.statusFieldSupported,
          ),
          if (TimesheetProvider.statusFieldSupported)
            _buildDetailRow(
              HugeIcons.strokeRoundedCheckmarkBadge01,
              'Status',
              _getStatusLabel(timesheet),
              isDark,
              isLast: true,
            ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(
    List<List<dynamic>> icon,
    String label,
    String value,
    bool isDark, {
    bool isLast = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[800] : Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
            ),
            child: HugeIcon(
              icon: icon,
              size: 18,
              color: isDark ? Colors.grey[300] : Colors.grey[600],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.manrope(
                    fontSize: 13,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: GoogleFonts.manrope(
                    fontSize: 15,
                    color: isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _handleMenuSelection(
    BuildContext context,
    String value,
    TimesheetModel ts,
  ) async {
    switch (value) {
      case 'edit':
        final result = await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => TimesheetEntryScreen(timesheet: ts),
          ),
        );
        if (result == true && context.mounted) {
          final provider =
              Provider.of<TimesheetProvider>(context, listen: false);
          final updated = provider.allTimesheets.firstWhere(
            (t) => t.id == ts.id,
            orElse: () => ts,
          );
          setState(() => timesheet = updated);
        }
        break;
      case 'delete':
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            return Dialog(
              backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              insetPadding: const EdgeInsets.symmetric(horizontal: 32),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Delete Timesheet',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Are you sure you want to delete this timesheet?',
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
            );
          },
        );
        if (confirmed == true && context.mounted) {
          setState(() => _isDeleting = true);
          final provider =
              Provider.of<TimesheetProvider>(context, listen: false);
          final success = await provider.deleteTimesheet(ts);
          if (!context.mounted) break;
          setState(() => _isDeleting = false);
          if (success) {
            CustomSnackbar.showSuccess(context, 'Timesheet deleted successfully');
            Navigator.pop(context);
          } else {
            CustomSnackbar.showError(
                context, 'Failed to delete timesheet. Please try again.');
          }
        }
        break;
    }
  }
}
