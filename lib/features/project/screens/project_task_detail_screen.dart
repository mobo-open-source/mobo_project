import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import '../model/task_model.dart';
import '../provider/task_provider.dart';
import '../../../features/profile/providers/profile_provider.dart';
import '../../../core/services/odoo_session_manager.dart';
import 'task_edit_screen.dart';
import 'package:mobo_project/features/project/widgets/attachment_widget.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:mobo_project/core/shared/widgets/empty_state_illustration.dart';

/// Detail screen for [task] with Subtasks, Description and Timeline tabs and
/// its attachments, with an action to edit the task.
class ProjectTaskDetailScreen extends StatefulWidget {
  /// Task to display; the screen refreshes it from the server.
  final TaskModel task;

  const ProjectTaskDetailScreen({super.key, required this.task});

  @override
  State<ProjectTaskDetailScreen> createState() => _ProjectTaskDetailScreenState();
}

class _ProjectTaskDetailScreenState extends State<ProjectTaskDetailScreen> {
  late TaskModel _task;
  List<TaskModel> _subtasks = [];
  bool _isLoadingHierarchy = true;
  bool _isRefreshing = false;
  late PageController _pageController;
  int _selectedTab = 0;
  // Faded to 0 and back for a tab jump that skips over a middle tab (e.g.
  // Subtasks -> Timeline) — see _goToTab below.
  double _tabContentOpacity = 1.0;
  final GlobalKey<AttachmentWidgetState> _attachmentKey =
      GlobalKey<AttachmentWidgetState>();

  @override
  void initState() {
    super.initState();
    _task = widget.task;
    _pageController = PageController();
    _loadHierarchyData();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _refreshTask() async {
    setState(() => _isRefreshing = true);
    try {
      final provider = context.read<TaskProvider>();
      final updatedTask = await provider.fetchTaskById(_task.id);
      if (updatedTask != null && mounted) {
        setState(() {
          _task = updatedTask;
        });
        await _loadHierarchyData();
      }
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _loadHierarchyData() async {
    final provider = context.read<TaskProvider>();
    final subtasks = await provider.fetchSubtasks(_task.id);
    await provider.fetchBlockingTasks(_task.dependOnIds);
    if (mounted) {
      setState(() {
        _subtasks = subtasks;
        _isLoadingHierarchy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = _task;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        title: Text(
          'Task Details',
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        leading: MoboBackButton(
          onPressed: () => Navigator.pop(context, true),
        ),
        titleSpacing: 4,
        actions: [
          if (_isRefreshing)
            const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            ),
          Consumer<ProfileProvider>(
            builder: (context, profileProvider, _) {
              final session = OdooSessionManager.getCachedSessionSync();
              final currentUserId = session?.userId;
              final isManager = profileProvider.isProjectManager;
              final isCreator = currentUserId != null && _task.createUid == currentUserId;
              final isAssignee = currentUserId != null && (_task.userIds.contains(currentUserId) || _task.userId == currentUserId);


              if (!isManager && !isCreator && !isAssignee) return const SizedBox.shrink();

              return IconButton(
                tooltip: 'Edit task',
                icon: HugeIcon(
                  icon: HugeIcons.strokeRoundedPencilEdit02,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  size: 26,
                ),
                onPressed: () async {
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => TaskEditScreen(task: _task)),
                  );
                  if (result is TaskModel) {
                    setState(() => _task = result);
                    _loadHierarchyData();
                    _attachmentKey.currentState?.refresh();
                  } else if (result == true) {
                    _refreshTask();
                    _attachmentKey.currentState?.refresh();
                  }
                },
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _isLoadingHierarchy
          ? _buildSkeletonBody(isDark)
          : Column(
              children: [
                // Header: top card + tab buttons
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTopSection(task, isDark),
                      const SizedBox(height: 16),
                      _buildTabButtons(isDark),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
                // Swipeable tab content
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isDark ? Colors.grey[900] : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.05),
                            blurRadius: 16,
                            spreadRadius: 2,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: AnimatedOpacity(
                          opacity: _tabContentOpacity,
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeInOut,
                          child: PageView(
                            controller: _pageController,
                            onPageChanged: (index) => setState(() => _selectedTab = index),
                            children: [
                              _buildSubtasksTab(isDark),
                              _buildDescriptionTab(isDark),
                              _buildTimelineTab(isDark),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _buildBottomBar(task, isDark),
              ],
            ),
    );
  }

  Widget _buildTopSection(TaskModel task, bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black26 : Colors.black.withValues(alpha: 0.05),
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
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '#${task.id}',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: ColorConstants.primaryRed,
                ),
              ),
              Builder(
                builder: (context) {
                  final hasStage = task.stageName != null && task.stageName!.isNotEmpty;
                  // Dark mode uses the same translucent green + green text as
                  // the dashboard's "Live" badge instead of a bright fill.
                  final Color badgeBg;
                  final Color badgeText;
                  if (hasStage) {
                    badgeBg = isDark
                        ? Colors.green.withValues(alpha: 0.22)
                        : const Color(0xFFDAF7E2);
                    badgeText = isDark
                        ? Colors.green.withValues(alpha: 0.95)
                        : const Color(0xFF218838);
                  } else {
                    badgeBg = isDark
                        ? Colors.white.withValues(alpha: 0.10)
                        : Colors.grey[200]!;
                    badgeText = isDark ? Colors.grey[400]! : Colors.grey[700]!;
                  }
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      task.stageName ?? 'No Stage',
                      style: TextStyle(
                        color: badgeText,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            task.name,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : Colors.black87,
            ),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          Text(
            task.projectName ?? 'Not Specified',
            style: TextStyle(
              fontSize: 14,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              HugeIcon(icon: HugeIcons.strokeRoundedUser03, size: 14, color: isDark ? Colors.grey[400]! : Colors.grey[600]!),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  task.userName ?? 'Unassigned',
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            task.dateDeadline != null ? DateFormat('MMM dd, yyyy').format(task.dateDeadline!) : 'No Deadline',
            style: const TextStyle(
              fontSize: 13,
              color: Color(0xFF0095FF),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabButtons(bool isDark) {
    return Row(
      children: [
        Flexible(child: _buildTabItem('Subtasks', 0, isDark)),
        const SizedBox(width: 8),
        Flexible(child: _buildTabItem('Description', 1, isDark)),
        const SizedBox(width: 8),
        Flexible(child: _buildTabItem('Timeline', 2, isDark)),
      ],
    );
  }

  /// Switches the tab body to [index]. Adjacent tabs (distance 1) get the
  /// normal PageView slide via animateToPage. A tab that skips over another
  /// one (e.g. Subtasks -> Timeline) would otherwise make animateToPage
  /// visibly scroll straight through the skipped tab's content, since it
  /// always animates the PageView's actual scroll offset — so that case
  /// fades the content out, jumps instantly to the target page underneath,
  /// then fades back in, reading as a clean cut instead of a slide past
  /// unrelated content.
  Future<void> _goToTab(int index) async {
    if (index == _selectedTab) return;
    final isAdjacent = (index - _selectedTab).abs() <= 1;

    if (isAdjacent) {
      setState(() => _selectedTab = index);
      await _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
      return;
    }

    setState(() => _tabContentOpacity = 0.0);
    await Future.delayed(const Duration(milliseconds: 180));
    if (!mounted) return;
    _pageController.jumpToPage(index);
    setState(() {
      _selectedTab = index;
      _tabContentOpacity = 1.0;
    });
  }

  Widget _buildTabItem(String label, int index, bool isDark) {
    final isSelected = _selectedTab == index;
    return GestureDetector(
      onTap: () => _goToTab(index),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? Colors.white : Colors.black)
              : (isDark ? Colors.grey[850] : Colors.white),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected
                ? (isDark ? Colors.white : Colors.black)
                : (isDark ? Colors.grey[800]! : Colors.grey[300]!),
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: isSelected
                ? (isDark ? Colors.black : Colors.white)
                : (isDark ? Colors.grey[400] : Colors.grey[700]),
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  Color _cardColor(bool isDark) =>
      isDark ? const Color(0xFF303030) : Colors.white;

  BoxDecoration _cardDecoration(bool isDark) => BoxDecoration(
        color: _cardColor(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      );

  /// Empty state card (icon in a ring, title, subtitle). The icon changes
  /// with the tab it is shown in.
  Widget _buildEmptyCard(
    bool isDark, {
    required EmptyStateKind kind,
    required List<List<dynamic>> icon,
    required String title,
    required String subtitle,
  }) {
    final muted = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    // Sits directly on the tab's own container (no extra card) and is
    // centred in whatever space is available, scrolling if it ever overflows.
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: constraints.maxHeight - 32,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                EmptyStateIllustration(kind: kind, icon: icon),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.grey[300] : Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, height: 1.4, color: muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSubtasksTab(bool isDark) {
    if (_subtasks.isEmpty) {
      return _buildEmptyCard(
        isDark,
        kind: EmptyStateKind.tasks,
        icon: HugeIcons.strokeRoundedTaskAdd01,
        title: 'No subtasks',
        subtitle: 'Break this task down by adding a subtask.',
      );
    }
    const accent = ColorConstants.primaryRed;
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _subtasks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final st = _subtasks[index];
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: _cardDecoration(isDark),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Center(
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedTask01,
                    size: 22,
                    color: accent,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      st.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Subtask ${index + 1}',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  (st.stageName ?? 'N/A').toUpperCase(),
                  style: const TextStyle(
                    color: accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDescriptionTab(bool isDark) {
    if (_task.description == null || _task.description!.isEmpty) {
      return _buildEmptyCard(
        isDark,
        kind: EmptyStateKind.description,
        icon: HugeIcons.strokeRoundedNote01,
        title: 'No description',
        subtitle: 'This task has no description yet.',
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Html(
        data: _task.description ?? '',
        style: {
          "body": Style(
            fontSize: FontSize(14.0),
            color: isDark ? Colors.white70 : Colors.black87,
            margin: Margins.zero,
            padding: HtmlPaddings.zero,
          ),
        },
      ),
    );
  }

  Widget _buildTimelineTab(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _buildDetailRow('Project', _task.projectName ?? 'Not Specified'),
          _buildDetailRow('Deadline', _task.dateDeadline != null ? DateFormat('MMM dd, yyyy').format(_task.dateDeadline!) : 'No Deadline'),
          _buildDetailRow('Parent Task', _task.parentName ?? 'None'),
          _buildDetailRow('Create Date', _task.createDate != null ? DateFormat('MMM dd, yyyy').format(_task.createDate!) : 'Unknown'),
          _buildDetailRow('Task ID', '#${_task.id}'),
          const SizedBox(height: 20),
          AttachmentWidget(
            key: _attachmentKey,
            taskId: _task.id,
            showUpload: true,
            uploadOnPick: true,
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildBottomBar(TaskModel task, bool isDark) {
    final remaining = (task.allocatedHours ?? 0) - (task.effectiveHours ?? 0);
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF2A1015) : const Color(0xFFFFE5EA),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black45 : Colors.black.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildTotalLabel('Allocated Hours', isDark),
                  _buildTotalValue(task.allocatedHours?.toStringAsFixed(2) ?? '0.00', isDark),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildTotalLabel('Effective Hours', isDark),
                  _buildTotalValue(task.effectiveHours?.toStringAsFixed(2) ?? '0.00', isDark),
                ],
              ),
            ),
            Container(
              color: ColorConstants.primaryRed,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Flexible(
                    child: Text(
                      'Remaining Hours',
                      style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    remaining.toStringAsFixed(2),
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotalLabel(String label, bool isDark) {
    return Text(
      label,
      style: TextStyle(
        color: isDark ? Colors.white70 : Colors.black87,
        fontSize: 14,
        fontWeight: FontWeight.w500,
      ),
    );
  }

  Widget _buildTotalValue(String value, bool isDark) {
    return Text(
      value,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black,
        fontSize: 14,
        fontWeight: FontWeight.bold,
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey)),
          Text(value,
              style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87)),
        ],
      ),
    );
  }

  Widget _buildSkeletonBody(bool isDark) {
    return ShimmerLoading(
      isDark: isDark,
      child: Column(
        children: [
          Expanded(
            child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top card placeholder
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ShimmerLoading.box(width: 80, height: 20, radius: 6),
                      ShimmerLoading.box(width: 90, height: 24, radius: 12),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Task name (fontSize:18, up to 3 lines in the real card)
                  ShimmerLoading.box(height: 20),
                  const SizedBox(height: 4),
                  // Project name (fontSize:14)
                  ShimmerLoading.box(width: 180, height: 16),
                  const SizedBox(height: 12),
                  // Assignee row: 14x14 user icon + name (fontSize:13)
                  Row(
                    children: [
                      ShimmerLoading.box(width: 14, height: 14, radius: 4),
                      const SizedBox(width: 4),
                      ShimmerLoading.box(width: 120, height: 13),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Deadline text (fontSize:13)
                  ShimmerLoading.box(width: 120, height: 13),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Tab chips placeholder: 3 equal Flexible tabs, matching
            // _buildTabButtons/_buildTabItem exactly (padding v:8, radius:12).
            Row(
              children: [
                for (var t = 0; t < 3; t++) ...[
                  if (t > 0) const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE6E6E6)),
                      ),
                      child: ShimmerLoading.box(
                        width: t == 1 ? 76 : 62,
                        height: 12,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            // Content card placeholder
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ShimmerLoading.box(width: 30, height: 12),
                          const SizedBox(width: 12),
                          Expanded(child: ShimmerLoading.box(height: 12)),
                          const SizedBox(width: 12),
                          ShimmerLoading.box(width: 60, height: 12),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ShimmerLoading.box(height: 1),
                      const SizedBox(height: 12),
                      ...List.generate(
                        5,
                        (_) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              ShimmerLoading.box(width: 24, height: 12),
                              const SizedBox(width: 12),
                              Expanded(child: ShimmerLoading.box(height: 12)),
                              const SizedBox(width: 12),
                              ShimmerLoading.box(width: 56, height: 20, radius: 12),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
          ),
          // Bottom hours bar (Allocated / Effective / Remaining), like the
          // real page's _buildBottomBar.
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              children: [
                for (var r = 0; r < 2; r++) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ShimmerLoading.box(width: 120, height: 14),
                      ShimmerLoading.box(width: 52, height: 14),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
          Container(
            width: double.infinity,
            color: const Color(0xFFF1F1F3),
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.of(context).padding.bottom,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                ShimmerLoading.box(width: 140, height: 16),
                ShimmerLoading.box(width: 64, height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
