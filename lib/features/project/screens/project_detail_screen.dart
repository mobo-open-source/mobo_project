import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:intl/intl.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:mobo_project/features/project/screens/project_task_list_screen.dart';
import 'package:mobo_project/features/project/screens/project_dashboard_screen.dart';
import 'package:mobo_project/features/project/screens/task_kanban_screen.dart';
import '../model/project_model.dart';
import '../widgets/chatter_widget.dart';
import 'project_milestone_screen.dart';

/// Read-only overview of [project]: key details, milestone progress, customer
/// satisfaction and the chatter, with shortcuts to its dashboard, tasks and milestones.
class ProjectDetailScreen extends StatefulWidget {
  /// Project to display.
  final ProjectModel project;

  const ProjectDetailScreen({super.key, required this.project});

  @override
  State<ProjectDetailScreen> createState() => _ProjectDetailScreenState();
}

class _ProjectDetailScreenState extends State<ProjectDetailScreen> {
  bool _isLoading = true;

  ProjectModel get project => widget.project;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _isLoading = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        leading: const MoboBackButton(),
        titleSpacing: 4,
        title: Text(
          project.displayName,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
        actions: [
          IconButton(
            icon: const HugeIcon(icon: HugeIcons.strokeRoundedDashboardSquare01, size: 24),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ProjectDashboardScreen(project: project)),
              );
            },
          ),

          const SizedBox(width: 8),
        ],
      ),
      body: _isLoading
          ? _buildShimmer(isDark)
          : SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionTitle('Project Overview'),
            const SizedBox(height: 12),
            _buildDetailGrid([
              _DetailItem(HugeIcons.strokeRoundedTask01, 'Open Tasks', project.openTaskCount.toString(),() {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ProjectTaskListScreen(
                    project: project,
                  )),
                );
              },),
              _DetailItem(Icons.view_kanban_rounded, 'Board', 'Quick Update', () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => TaskKanbanScreen(
                    projectId: project.id,
                    projectName: project.displayName,
                  )),
                );
              }),
              _DetailItem(HugeIcons.strokeRoundedFlag01, 'Milestones', '${project.milestoneCountReached}/${project.milestoneCount}',() {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ProjectMilestoneScreen(project: project)),
                );
              },),
              _DetailItem(HugeIcons.strokeRoundedUser03, 'Manager', project.userName ?? 'Not Set',() {
              },),
            ]),
            const SizedBox(height: 24),
            if (project.allowMilestones && project.milestoneCount > 0) ...[
              _buildSectionTitle('Milestone Progress'),
              const SizedBox(height: 12),
              _buildMilestoneProgress(),
              const SizedBox(height: 24),
            ],
            if (project.ratingActive && project.ratingCount > 0) ...[
              _buildSectionTitle('Customer Satisfaction'),
              const SizedBox(height: 12),
              _buildRatingCard(),
              const SizedBox(height: 24),
            ],
            _buildSectionTitle('Technical Details'),
            const SizedBox(height: 12),
            _buildDetailRow('Project ID', project.id.toString()),
            _buildDetailRow('Email Alias', project.aliasEmail ?? 'No email alias'),
            _buildDetailRow('Start Date', project.dateStart != null ? DateFormat('MMM dd, yyyy').format(project.dateStart!) : 'Not Set'),
            _buildDetailRow('End Date', project.date != null ? DateFormat('MMM dd, yyyy').format(project.date!) : 'Not Set'),
            _buildDetailRow('Stage', project.stageName ?? 'No Stage'),
            _buildDetailRow('Active', project.isActive ? 'Yes' : 'No'),
            _buildDetailRow('Privacy', project.privacyVisibility?.toUpperCase() ?? 'Not Set'),
            const SizedBox(height: 24),
            ChatterWidget(resId: project.id, model: 'project.project'),
          ],
          ),
        ),
    );
  }

  Widget _buildShimmer(bool isDark) {
    // widget.project is already available while _isLoading is true (the
    // loading flag is just a fixed artificial delay, not a data fetch), so
    // the shimmer can mirror the real conditional sections (milestones,
    // rating) exactly instead of guessing.
    return ShimmerLoading(
      isDark: isDark,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // "Project Overview" section title (fontSize 18 → ~22 line)
            ShimmerLoading.box(width: 140, height: 20),
            const SizedBox(height: 12),
            // 4 grid cards: padding 12, [icon 20 | label 11 / value 14 bold]
            GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 2,
              childAspectRatio: 2.2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              children: List.generate(4, (_) => Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    ShimmerLoading.box(width: 20, height: 20, radius: 6),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ShimmerLoading.box(width: 60, height: 11),
                          const SizedBox(height: 4),
                          ShimmerLoading.box(width: 80, height: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              )),
            ),
            const SizedBox(height: 24),
            if (project.allowMilestones && project.milestoneCount > 0) ...[
              ShimmerLoading.box(width: 170, height: 20),
              const SizedBox(height: 12),
              // Card: padding 16, [“% Completed” | “x/y Milestones”] + 10px bar
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        ShimmerLoading.box(width: 100, height: 16),
                        ShimmerLoading.box(width: 110, height: 16),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ShimmerLoading.box(height: 10, radius: 10),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
            if (project.ratingActive && project.ratingCount > 0) ...[
              ShimmerLoading.box(width: 200, height: 20),
              const SizedBox(height: 12),
              // Card: padding 16, [icon 32 | “Average Rating” 16 / “Based on” 13]
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    ShimmerLoading.circle(size: 32),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ShimmerLoading.box(width: 180, height: 18),
                          const SizedBox(height: 4),
                          ShimmerLoading.box(width: 120, height: 14),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
            // "Technical Details" title
            ShimmerLoading.box(width: 160, height: 20),
            const SizedBox(height: 12),
            // Project ID, Email Alias, Start Date, End Date, Stage, Active,
            // Privacy — plain label (grey) / value (bold) rows, 12px apart
            ...List.generate(7, (_) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ShimmerLoading.box(width: 90, height: 16),
                  ShimmerLoading.box(width: 110, height: 16),
                ],
              ),
            )),
            const SizedBox(height: 24),
            // Chatter: "Collaboration" title + composer card + messages
            ShimmerLoading.box(width: 130, height: 20),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  ShimmerLoading.box(width: 160, height: 16),
                  const SizedBox(height: 56),
                  Row(
                    children: [
                      ShimmerLoading.box(width: 90, height: 16),
                      const SizedBox(width: 12),
                      ShimmerLoading.box(width: 40, height: 22, radius: 11),
                      const Spacer(),
                      ShimmerLoading.circle(size: 28),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
            const SizedBox(height: 20),
            ...List.generate(2, (i) => Padding(
              padding: EdgeInsets.only(bottom: i == 0 ? 24 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ShimmerLoading.box(width: 110, height: 16),
                      ShimmerLoading.box(width: 90, height: 12),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ShimmerLoading.box(height: 14),
                  const SizedBox(height: 6),
                  ShimmerLoading.box(width: 200, height: 14),
                ],
              ),
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    );
  }

  Widget _buildDetailGrid(List<_DetailItem> items) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      childAspectRatio: 2.2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      children: items.map((item) => _buildGridItem(item)).toList(),
    );
  }

  Widget _buildGridItem(_DetailItem item) {
    return GestureDetector(
      onTap: item.onPressed,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.withValues(alpha: 0.1)),
        ),
        child: Row(
          children: [
            item.icon is IconData
                ? Icon(item.icon as IconData, color: ColorConstants.primaryRed, size: 20)
                : HugeIcon(icon: item.icon as List<List<dynamic>>, color: ColorConstants.primaryRed, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(item.label, style: const TextStyle(color: Colors.grey, fontSize: 11)),
                  const SizedBox(height: 2),
                  Text(item.value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14), overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMilestoneProgress() {
    final progress = project.milestoneCount > 0 ? project.milestoneCountReached / project.milestoneCount : 0.0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${(progress * 100).toInt()}% Completed', style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('${project.milestoneCountReached}/${project.milestoneCount} Milestones', style: const TextStyle(color: Colors.grey)),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: Colors.grey.withValues(alpha: 0.2),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.green),
              minHeight: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRatingCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          HugeIcon(
            icon: project.ratingAvg >= 3.66
                ? HugeIcons.strokeRoundedHappy
                : project.ratingAvg >= 2.33
                    ? HugeIcons.strokeRoundedSmile
                    : HugeIcons.strokeRoundedSad01,
            color: project.ratingAvg >= 3.66
                ? Colors.green
                : project.ratingAvg >= 2.33
                    ? Colors.orange
                    : Colors.red,
            size: 32,
          ),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Average Rating: ${project.ratingAvg.toStringAsFixed(1)} / 5',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
              ),
              Text(
                'Based on ${project.ratingCount} reviews',
                style: const TextStyle(color: Colors.grey, fontSize: 13),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// One labelled row (icon, label, value, optional tap action) in the project overview.
class _DetailItem {
  final dynamic icon;
  final String label;
  final String value;
  final VoidCallback? onPressed;
  _DetailItem(this.icon, this.label, this.value, this.onPressed);
}
