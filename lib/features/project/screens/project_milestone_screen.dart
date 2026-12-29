import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/shared/widgets/app_empty_state.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import '../model/project_model.dart';
import '../model/milestone_model.dart';
import '../provider/project_provider.dart';

/// Screen listing the milestones of [project], where each one can be toggled as reached.
class ProjectMilestoneScreen extends StatefulWidget {
  /// Project whose milestones are shown.
  final ProjectModel project;

  const ProjectMilestoneScreen({super.key, required this.project});

  @override
  State<ProjectMilestoneScreen> createState() => _ProjectMilestoneScreenState();
}

class _ProjectMilestoneScreenState extends State<ProjectMilestoneScreen> {
  List<MilestoneModel> _milestones = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadMilestones();
  }

  Future<void> _loadMilestones() async {
    final milestones = await context.read<ProjectProvider>().fetchMilestones(widget.project.id);
    if (mounted) {
      setState(() {
        _milestones = milestones;
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleMilestone(MilestoneModel milestone) async {
    final success = await context.read<ProjectProvider>().updateMilestone(milestone.id, !milestone.isReached);
    if (success) {
      _loadMilestones();
    }
  }

  Widget _buildEmptyState() {
    return const AppEmptyState(
      title: 'No Milestones',
      subtitle: 'This project has no milestones defined yet.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const MoboBackButton(),
        titleSpacing: 4,
        title: const Text('Project Milestones'),
      ),
      body: _isLoading
          ? Builder(
              builder: (context) {
                final isDark = Theme.of(context).brightness == Brightness.dark;
                return ShimmerLoading(
                  isDark: isDark,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: 5,
                    itemBuilder: (_, __) => Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          ShimmerLoading.circle(size: 22),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ShimmerLoading.box(height: 14),
                                const SizedBox(height: 6),
                                ShimmerLoading.box(width: 130, height: 12),
                              ],
                            ),
                          ),
                          ShimmerLoading.box(width: 24, height: 24, radius: 4),
                        ],
                      ),
                    ),
                  ),
                );
              },
            )
          : _milestones.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _milestones.length,
                  itemBuilder: (context, index) {
                    final milestone = _milestones[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: HugeIcon(
                          icon: milestone.isReached ? HugeIcons.strokeRoundedCheckmarkCircle01 : HugeIcons.strokeRoundedCircle,
                          color: milestone.isReached ? Colors.green : Colors.grey,
                          size: 22,
                        ),
                        title: Text(
                          milestone.name,
                          style: TextStyle(
                            decoration: milestone.isReached ? TextDecoration.lineThrough : null,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        subtitle: milestone.deadline != null
                            ? Text('Deadline: ${DateFormat('MMM dd, yyyy').format(milestone.deadline!)}')
                            : null,
                        trailing: Checkbox(
                          value: milestone.isReached,
                          onChanged: (_) => _toggleMilestone(milestone),
                          activeColor: ColorConstants.primaryRed,
                        ),
                        onTap: () => _toggleMilestone(milestone),
                      ),
                    );
                  },
                ),
    );
  }
}
