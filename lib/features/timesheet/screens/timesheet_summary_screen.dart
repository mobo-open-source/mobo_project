import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import '../provider/timesheet_provider.dart';
import '../model/timesheet_model.dart';

/// Time summary with Daily and Weekly tabs showing hours logged against daily and weekly targets.
class TimesheetSummaryScreen extends StatefulWidget {
  const TimesheetSummaryScreen({super.key});

  @override
  State<TimesheetSummaryScreen> createState() => _TimesheetSummaryScreenState();
}

/// State for [TimesheetSummaryScreen]; owns the tab controller and the 8h daily / 40h weekly targets.
class _TimesheetSummaryScreenState extends State<TimesheetSummaryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final double _dailyTarget = 8.0;
  final double _weeklyTarget = 40.0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final provider = context.watch<TimesheetProvider>();

    return Scaffold(
      appBar: AppBar(
        leading: const MoboBackButton(),
        title: Text(
          'Time Summary',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black,
            fontSize: 23,
          ),
        ),
        bottom: TabBar(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
          indicator: BoxDecoration(
            color: Colors.black,
            borderRadius: BorderRadius.circular(25),
          ),
          controller: _tabController,
          dividerColor: Colors.transparent,
          labelColor: Colors.white,
          unselectedLabelColor: isDark ? Colors.white70 : Colors.black87,
          indicatorPadding: const EdgeInsets.symmetric(vertical: 6),
          overlayColor: WidgetStateProperty.all(Colors.transparent),
          indicatorSize: TabBarIndicatorSize.label,
          tabs: [
            Tab(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.3)
                        : Colors.black.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    HugeIcon(icon: HugeIcons.strokeRoundedTime04, size: 20),
                    SizedBox(width: 10),
                    const Text(
                      'Daily',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
            Tab(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(25),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.3)
                        : Colors.black.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    HugeIcon(icon: HugeIcons.strokeRoundedCalendar02, size: 20),
                    SizedBox(width: 10),
                    const Text(
                      'Weekly',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      body: (provider.isLoading && provider.allTimesheets.isEmpty)
          ? _buildShimmer(isDark)
          : Column(
              children: [
                _buildOverviewCards(provider, isDark),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildDailyView(provider, isDark),
                      _buildWeeklyView(provider, isDark),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildShimmer(bool isDark) {
    Widget miniCard() {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ShimmerLoading.box(width: 18, height: 18),
              const SizedBox(height: 8),
              ShimmerLoading.box(width: 60, height: 18),
              const SizedBox(height: 2),
              ShimmerLoading.box(width: 40, height: 11),
              const SizedBox(height: 8),
              ShimmerLoading.box(width: double.infinity, height: 4, radius: 4),
            ],
          ),
        ),
      );
    }

    // Mirrors _buildDayCard's collapsed ExpansionTile row: margin:bottom:12,
    // radius:16, leading 48×48 r:12, title [hours h:18 | entries h:12],
    // trailing status pill (px:9 py:4, fontSize:11, r:12) ~22px tall.
    Widget dayCard() {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            ShimmerLoading.box(width: 48, height: 48, radius: 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ShimmerLoading.box(width: 60, height: 18),
                  const SizedBox(height: 6),
                  ShimmerLoading.box(width: 80, height: 12),
                ],
              ),
            ),
            ShimmerLoading.box(width: 48, height: 22, radius: 12),
          ],
        ),
      );
    }

    return ShimmerLoading(
      isDark: isDark,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                miniCard(),
                const SizedBox(width: 12),
                miniCard(),
                const SizedBox(width: 12),
                miniCard(),
              ],
            ),
            const SizedBox(height: 16),
            ...List.generate(6, (_) => dayCard()),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewCards(TimesheetProvider provider, bool isDark) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          Expanded(
            child: _buildMiniCard(
              'Today',
              TimesheetModel.formatHours(provider.todayHours),
              _dailyTarget,
              provider.todayHours,
              Icons.wb_sunny_rounded,
              const Color(0xFFFF9500),
              isDark,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildMiniCard(
              'This Week',
              TimesheetModel.formatHours(provider.weeklyHours),
              _weeklyTarget,
              provider.weeklyHours,
              HugeIcons.strokeRoundedCalendar03,
              const Color(0xFF007AFF),
              isDark,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildMiniCard(
              'Month',
              TimesheetModel.formatHours(provider.monthlyHours),
              160.0,
              provider.monthlyHours,
              HugeIcons.strokeRoundedCalendar03,
              const Color(0xFF22C55E),
              isDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiniCard(
    String label,
    String value,
    double target,
    double current,
    dynamic icon,
    Color color,
    bool isDark,
  ) {
    final progress = (current / target).clamp(0.0, 1.0);
    return Container(
      padding: const EdgeInsets.all(12),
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
          icon is IconData
              ? Icon(icon, color: color, size: 18)
              : HugeIcon(icon: icon, color: color, size: 18),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(fontSize: 11, color: Colors.grey[500])),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: color.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation(color),
              minHeight: 4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyView(TimesheetProvider provider, bool isDark) {
    final breakdown = provider.getDailyBreakdown(days: 14);

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      itemCount: breakdown.length,
      itemBuilder: (context, index) {
        final day = breakdown[index];
        final date = day['date'] as DateTime;
        final hours = day['hours'] as double;
        final entries = day['entries'] as int;
        final timesheets = day['timesheets'] as List<TimesheetModel>;
        final isToday =
            DateFormat('yyyy-MM-dd').format(date) ==
            DateFormat('yyyy-MM-dd').format(DateTime.now());
        final progress = (hours / _dailyTarget).clamp(0.0, 1.0);

        return _buildDayCard(
          date: date,
          dayLabel: day['dayLabel'] as String,
          dateLabel: day['dateLabel'] as String,
          hours: hours,
          entries: entries,
          progress: progress,
          isToday: isToday,
          isDark: isDark,
          timesheets: timesheets,
        );
      },
    );
  }

  Widget _buildDayCard({
    required DateTime date,
    required String dayLabel,
    required String dateLabel,
    required double hours,
    required int entries,
    required double progress,
    required bool isToday,
    required bool isDark,
    required List<TimesheetModel> timesheets,
  }) {
    Color statusColor;
    String statusText;
    if (hours >= _dailyTarget) {
      statusColor = Colors.green;
      statusText = 'Complete';
    } else if (hours > 0) {
      statusColor = Colors.orange;
      statusText = '${(hours / _dailyTarget * 100).toInt()}%';
    } else {
      statusColor = Colors.grey;
      statusText = 'No hours';
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: isToday
            ? Border.all(
                color: ColorConstants.primaryRed.withValues(alpha: 0.5),
                width: 1.5,
              )
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            spreadRadius: 2,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          childrenPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 0,
          ),
          leading: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: isToday
                  ? ColorConstants.primaryRed.withValues(alpha: 0.1)
                  : (isDark ? Colors.grey[800] : Colors.grey[100]),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  dayLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isToday ? ColorConstants.primaryRed : Colors.grey,
                  ),
                ),
                Text(
                  date.day.toString(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isToday
                        ? ColorConstants.primaryRed
                        : (isDark ? Colors.white : Colors.black87),
                  ),
                ),
              ],
            ),
          ),
          title: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          TimesheetModel.formatHours(hours),
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        if (isToday) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: ColorConstants.primaryRed,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'TODAY',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '$entries ${entries == 1 ? 'entry' : 'entries'}',
                      style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.15)
                      : statusColor.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    color: isDark ? Colors.white : statusColor,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.1,
                  ),
                ),
              ),
            ],
          ),
          children: [
            if (timesheets.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  children: [
                    // Progress bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        backgroundColor: ColorConstants.primaryRed.withValues(
                          alpha: 0.1,
                        ),
                        valueColor: AlwaysStoppedAnimation(
                          hours >= _dailyTarget
                              ? Colors.green
                              : ColorConstants.primaryRed,
                        ),
                        minHeight: 6,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...timesheets.map(
                      (ts) => _buildTimesheetMiniRow(ts, isDark),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimesheetMiniRow(TimesheetModel ts, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 32,
            decoration: BoxDecoration(
              color: ColorConstants.primaryRed.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ts.name.isEmpty ? (ts.projectName ?? 'Timesheet') : ts.name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (ts.projectName != null)
                  Text(
                    ts.projectName!,
                    style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                  ),
              ],
            ),
          ),
          Text(
            ts.formattedUnitAmount,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              color: ColorConstants.primaryRed,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeeklyView(TimesheetProvider provider, bool isDark) {
    final breakdown = provider.getWeeklyBreakdown(weeks: 8);

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      itemCount: breakdown.length,
      itemBuilder: (context, index) {
        final week = breakdown[index];
        final hours = week['hours'] as double;
        final entries = week['entries'] as int;
        final progress = (hours / _weeklyTarget).clamp(0.0, 1.0);
        final weekStart = week['weekStart'] as DateTime;
        final weekEnd = week['weekEnd'] as DateTime;

        final now = DateTime.now();
        final isCurrentWeek =
            now.isAfter(weekStart.subtract(const Duration(days: 1))) &&
            now.isBefore(weekEnd.add(const Duration(days: 1)));

        return _buildWeekCard(
          label: week['label'] as String,
          hours: hours,
          entries: entries,
          progress: progress,
          isCurrentWeek: isCurrentWeek,
          weekStart: weekStart,
          weekEnd: weekEnd,
          isDark: isDark,
        );
      },
    );
  }

  Widget _buildWeekCard({
    required String label,
    required double hours,
    required int entries,
    required double progress,
    required bool isCurrentWeek,
    required DateTime weekStart,
    required DateTime weekEnd,
    required bool isDark,
  }) {
    Color progressColor;
    if (hours >= _weeklyTarget) {
      progressColor = const Color(0xFF22C55E);
    } else if (hours >= _weeklyTarget * 0.5) {
      progressColor = const Color(0xFFFF9500);
    } else {
      progressColor = ColorConstants.primaryRed;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: isCurrentWeek
            ? Border.all(
                color: ColorConstants.primaryRed.withValues(alpha: 0.5),
                width: 1.5,
              )
            : null,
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
            children: [
              const HugeIcon(
                icon: HugeIcons.strokeRoundedCalendar03,
                color: ColorConstants.primaryRed,
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        if (isCurrentWeek) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: ColorConstants.primaryRed,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'CURRENT',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      '${DateFormat('MMM dd').format(weekStart)} - ${DateFormat('MMM dd').format(weekEnd)}',
                      style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    TimesheetModel.formatHours(hours),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  Text(
                    '$entries entries',
                    style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    backgroundColor: progressColor.withValues(alpha: 0.12),
                    valueColor: AlwaysStoppedAnimation(progressColor),
                    minHeight: 6,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${(progress * 100).toInt()}%',
                style: TextStyle(
                  color: progressColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
