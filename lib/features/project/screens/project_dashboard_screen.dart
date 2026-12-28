import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import '../model/project_model.dart';
import '../provider/task_provider.dart';

/// Per-project dashboard showing completion progress, overdue tasks and a
/// breakdown of tasks by stage, computed from the project's tasks.
class ProjectDashboardScreen extends StatefulWidget {
  /// Project the dashboard is built for.
  final ProjectModel project;

  const ProjectDashboardScreen({super.key, required this.project});

  @override
  State<ProjectDashboardScreen> createState() => _ProjectDashboardScreenState();
}

class _ProjectDashboardScreenState extends State<ProjectDashboardScreen> {
  bool _isLoading = true;
  Map<String, int> _tasksByStage = {};
  int _overdueTasks = 0;
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDashboardData();
    });
  }

  Future<void> _loadDashboardData() async {
    final provider = context.read<TaskProvider>();
    // Fetch all tasks for this project to compute dashboard stats
    await provider.fetchTasks(widget.project.id, forceRefresh: true);
    final tasks = provider.tasks;
    
    final now = DateTime.now();

    Map<String, int> stageMap = {};
    int overdue = 0;

    // We'd ideally get current user ID from session
    // For now, let's assume we can compute it if we had the session
    // But since we can't easily get it here without more provider calls, 
    // we'll just show status grouped data.

    for (var task in tasks) {
      final stage = task.stageName ?? 'Unknown';
      stageMap[stage] = (stageMap[stage] ?? 0) + 1;
      
      if (task.dateDeadline != null && task.dateDeadline!.isBefore(now) && task.kanbanState != 'done') {
        overdue++;
      }
    }

    if (mounted) {
      setState(() {
        _tasksByStage = stageMap;
        _overdueTasks = overdue;
        _progress = widget.project.taskCount > 0 
            ? (widget.project.taskCount - widget.project.openTaskCount) / widget.project.taskCount 
            : 0;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        leading: const MoboBackButton(),
        titleSpacing: 4,
        title: Text('${widget.project.displayName} Dashboard'),
      ),
      body: _isLoading
          ? _buildShimmer(isDark)
          : RefreshIndicator(
          onRefresh: _loadDashboardData,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _buildProgressCard(),
              const SizedBox(height: 20),
              _buildHealthMetrics(),
              const SizedBox(height: 20),
              _buildQuickStats(),
              const SizedBox(height: 24),
              const Text('Tasks by Stage', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              _buildStageBreakdown(),
            ],
          ),
        ),
    );
  }

  Widget _buildShimmer(bool isDark) {
    return ShimmerLoading(
      isDark: isDark,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Progress card: title, progress ring, "x of y tasks completed"
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                ShimmerLoading.box(width: 170, height: 16),
                const SizedBox(height: 16),
                ShimmerLoading.circle(size: 100),
                const SizedBox(height: 16),
                ShimmerLoading.box(width: 150, height: 14),
              ],
            ),
          ),
          const SizedBox(height: 20),
          // Health metrics row: [icon | value / label] x2
          Row(
            children: [
              for (var i = 0; i < 2; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        ShimmerLoading.box(width: 20, height: 20, radius: 6),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ShimmerLoading.box(width: 44, height: 16),
                              const SizedBox(height: 6),
                              ShimmerLoading.box(width: 70, height: 11),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 20),
          // Quick stats: icon, value, label
          Row(
            children: [
              for (var i = 0; i < 2; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ShimmerLoading.box(width: 24, height: 24, radius: 7),
                        const SizedBox(height: 12),
                        ShimmerLoading.box(width: 40, height: 24),
                        const SizedBox(height: 6),
                        ShimmerLoading.box(width: 90, height: 12),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 24),
          ShimmerLoading.box(width: 160, height: 16),
          const SizedBox(height: 12),
          ...List.generate(3, (_) => Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Stage name (left) + "N tasks" count (right), spaceBetween —
                // matches _buildStageBreakdown's label row exactly.
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    ShimmerLoading.box(width: 100, height: 13),
                    ShimmerLoading.box(width: 60, height: 13),
                  ],
                ),
                const SizedBox(height: 8),
                ShimmerLoading.box(height: 8, radius: 4),
              ],
            ),
          )),
        ],
      ),
    );
  }

  Widget _buildProgressCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [ColorConstants.primaryRed, Color(0xFFD44B6E)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          const Text('Total Project Progress', style: TextStyle(color: Colors.white, fontSize: 16)),
          const SizedBox(height: 16),
          Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                height: 100,
                width: 100,
                child: CircularProgressIndicator(
                  value: _progress,
                  strokeWidth: 10,
                  backgroundColor: Colors.white.withValues(alpha: 0.2),
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              ),
              Text(
                '${(_progress * 100).toInt()}%',
                style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '${widget.project.taskCount - widget.project.openTaskCount} of ${widget.project.taskCount} tasks completed',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.8)),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStats() {
    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            'Overdue Tasks',
            _overdueTasks.toString(),
            HugeIcons.strokeRoundedAlert01,
            Colors.orange,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildStatCard(
            'Open Tasks',
            widget.project.openTaskCount.toString(),
            HugeIcons.strokeRoundedTask01,
            ColorConstants.primaryRed,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, List<List<dynamic>> icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HugeIcon(icon: icon, color: color, size: 24),
          const SizedBox(height: 12),
          Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildHealthMetrics() {
    return Row(
      children: [
        Expanded(
          child: _buildHealthCard(
            'Satisfaction',
            '${widget.project.percentageSatisfactionProject?.toInt() ?? 0}%',
            HugeIcons.strokeRoundedHappy,
            Colors.green,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildHealthCard(
            'Milestones',
            '${widget.project.milestoneCountReached}/${widget.project.milestoneCount}',
            HugeIcons.strokeRoundedFlag01,
            Colors.blue,
          ),
        ),
      ],
    );
  }

  Widget _buildHealthCard(String label, String value, List<List<dynamic>> icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          HugeIcon(icon: icon, color: color, size: 20),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              Text(label, style: const TextStyle(color: Colors.grey, fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStageBreakdown() {
    if (_tasksByStage.isEmpty) return const Text('No stage data available');

    return Column(
      children: _tasksByStage.entries.map((entry) {
        final percentage = widget.project.taskCount > 0 ? entry.value / widget.project.taskCount : 0.0;
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(entry.key, style: const TextStyle(fontWeight: FontWeight.w500)),
                  Text('${entry.value} tasks', style: const TextStyle(color: Colors.grey)),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: LinearProgressIndicator(
                  value: percentage,
                  backgroundColor: Colors.grey.withValues(alpha: 0.1),
                  valueColor: AlwaysStoppedAnimation<Color>(ColorConstants.primaryRed.withValues(alpha: 0.6)),
                  minHeight: 8,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}
