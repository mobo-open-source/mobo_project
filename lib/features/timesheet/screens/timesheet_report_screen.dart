import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:mobo_project/core/shared/widgets/app_empty_state.dart';
import '../provider/timesheet_provider.dart';
import '../model/timesheet_model.dart';

/// Report screen that aggregates logged hours by week or month and shows a total plus one card per period.
class TimesheetReportScreen extends StatefulWidget {
  const TimesheetReportScreen({super.key});

  @override
  State<TimesheetReportScreen> createState() => _TimesheetReportScreenState();
}

/// State for [TimesheetReportScreen]; tracks the weekly/monthly selection and builds the report rows.
class _TimesheetReportScreenState extends State<TimesheetReportScreen> {
  String _period = 'weekly'; // weekly, monthly

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TimesheetProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reports = _generateReport(provider.allTimesheets);
    final totalHours = reports.fold(
      0.0,
      (sum, item) => sum + (item['hours'] as double),
    );

    return Scaffold(
      appBar: AppBar(
        leading: const MoboBackButton(),
        titleSpacing: 4,
        elevation: 0,
        title: Text(
          'Timesheet Reports',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black,
            fontSize: 23,
          ),
        ),
      ),
      body: (provider.isLoading && provider.allTimesheets.isEmpty)
          ? _buildShimmer(isDark)
          : Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            _buildSummaryHeader(totalHours, isDark),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: SegmentedButton<String>(
                style: SegmentedButton.styleFrom(
                  selectedBackgroundColor: isDark ? Colors.white : Colors.black,
                  selectedForegroundColor: Colors.white,
                  side: BorderSide(
                    color: isDark ? Colors.white.withValues(alpha: 0.2):Colors.black.withValues(alpha: 0.2),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: 'weekly',
                    label: Text(
                      'Weekly',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                  ButtonSegment(
                    value: 'monthly',
                    label: Text(
                      'Monthly',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
                selected: {_period},
                onSelectionChanged: (newSelection) {
                  setState(() => _period = newSelection.first);
                },
              ),
            ),
            Expanded(
              child: reports.isEmpty
                  ? _buildEmptyState()
                  : ListView.builder(
                      itemCount: reports.length,
                      itemBuilder: (context, index) {
                        final item = reports[index];
                        final maxHours = reports
                            .map((e) => e['hours'] as double)
                            .reduce((a, b) => a > b ? a : b);
                        return _buildReportCard(item, maxHours, isDark);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShimmer(bool isDark) {
    Widget reportCard() {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ShimmerLoading.box(width: 120, height: 16),
                ShimmerLoading.box(width: 50, height: 16),
              ],
            ),
            const SizedBox(height: 12),
            ShimmerLoading.box(width: double.infinity, height: 8, radius: 4),
          ],
        ),
      );
    }

    return ShimmerLoading(
      isDark: isDark,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Mirrors _buildSummaryHeader: padding:all:16, radius:24, content
            // centered (Column default crossAxisAlignment) — TOTAL HOURS label
            // fontSize:12, big number fontSize:48, subtitle fontSize:13.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  ShimmerLoading.box(width: 80, height: 12),
                  const SizedBox(height: 8),
                  ShimmerLoading.box(width: 120, height: 48),
                  const SizedBox(height: 4),
                  ShimmerLoading.box(width: 150, height: 13),
                ],
              ),
            ),
            // Mirrors the weekly/monthly SegmentedButton:
            // Padding(h:24, v:24) around a rounded control.
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 24,
              ),
              child: ShimmerLoading.box(width: double.infinity, height: 36, radius: 8),
            ),
            ...List.generate(5, (_) => reportCard()),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryHeader(double totalHours, bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            spreadRadius: 2,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            Text(
              'TOTAL HOURS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey[500],
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              TimesheetModel.formatHours(totalHours),
              style: const TextStyle(
                fontSize: 48,
                fontWeight: FontWeight.bold,
                color: ColorConstants.primaryRed,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Across all ${_period} entries',
              style: TextStyle(color: Colors.grey[600], fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return const AppEmptyState(
      title: 'No Report Data',
      subtitle: 'No timesheet entries found for the selected period.',
    );
  }

  List<Map<String, dynamic>> _generateReport(timesheets) {
    Map<String, double> grouped = {};

    for (var ts in timesheets) {
      String key;
      if (_period == 'weekly') {
        final weekStart = ts.date.subtract(Duration(days: ts.date.weekday - 1));
        key = 'Week of ${DateFormat('MMM dd').format(weekStart)}';
      } else {
        key = DateFormat('MMMM yyyy').format(ts.date);
      }
      grouped[key] = (grouped[key] ?? 0) + ts.unitAmount;
    }

    // Add active timer if it exists
    final timesheetProvider = context.read<TimesheetProvider>();
    if (timesheetProvider.isTimerRunning) {
      String activeKey;
      final now = DateTime.now();
      if (_period == 'weekly') {
        final weekStart = now.subtract(Duration(days: now.weekday - 1));
        activeKey = 'Week of ${DateFormat('MMM dd').format(weekStart)}';
      } else {
        activeKey = DateFormat('MMMM yyyy').format(now);
      }
      grouped[activeKey] = (grouped[activeKey] ?? 0) + (timesheetProvider.currentDuration.inSeconds / 3600.0);
    }

    return grouped.entries
        .map((e) => {'label': e.key, 'hours': e.value})
        .toList();
  }

  Widget _buildReportCard(
    Map<String, dynamic> item,
    double maxHours,
    bool isDark,
  ) {
    final double hours = item['hours'];
    final double percentage = maxHours > 0 ? hours / maxHours : 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            spreadRadius: 2,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                item['label'],
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              Text(
                TimesheetModel.formatHours(hours),
                style: const TextStyle(
                  color: ColorConstants.primaryRed,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Stack(
            children: [
              Container(
                height: 8,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.grey[200]?.withValues(alpha: isDark ? 0.1 : 1),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              FractionallySizedBox(
                widthFactor: percentage.clamp(0.01, 1.0),
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    color: ColorConstants.primaryRed,
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: [
                      BoxShadow(
                        color: ColorConstants.primaryRed.withValues(alpha: 0.3),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
