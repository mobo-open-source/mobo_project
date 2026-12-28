import 'package:mobo_project/core/shared/widgets/dialogs/saving_dialog.dart';
import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_dropdown_option_tile.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_section_card.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:mobo_project/core/widgets/voice_dictation_widget.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_project/core/shared/widgets/pickers/duration_picker_sheet.dart';
import '../provider/timesheet_provider.dart';
import '../../project/provider/project_provider.dart';
import '../../project/provider/task_provider.dart';
import '../utils/timesheet_save_feedback.dart';

/// Simplified form for logging time quickly: pick a project (and optionally a task), set hours and date, and save.
class QuickLogScreen extends StatefulWidget {
  const QuickLogScreen({super.key});

  @override
  State<QuickLogScreen> createState() => _QuickLogScreenState();
}

/// State for [QuickLogScreen]; manages the form fields, task loading and save.
class _QuickLogScreenState extends State<QuickLogScreen>
    with SingleTickerProviderStateMixin {
  final _descriptionController = TextEditingController();
  final _hoursController = TextEditingController(text: '1.0');
  DateTime _date = DateTime.now();
  int? _selectedProjectId;
  int? _selectedTaskId;
  String? _selectedProjectName;
  String? _selectedTaskName;
  bool _isSaving = false;

  List<Map<String, dynamic>> _tasks = [];
  bool _isLoadingTasks = false;

  bool get _canQuickLog {
    if (_isSaving) return false;
    // Minimum 1 minute — anything smaller isn't a meaningful timesheet entry.
    final hoursValid = (double.tryParse(_hoursController.text) ?? 0) >= 1 / 60;
    return _selectedProjectId != null && hoursValid;
  }

  String get _liveFormattedHours {
    final hours = double.tryParse(_hoursController.text.trim()) ?? 0.0;
    final totalMinutes = (hours * 60).round();
    final h = totalMinutes ~/ 60;
    final m = totalMinutes % 60;
    if (h == 0) return '${m}m';
    if (m == 0) return '${h}h';
    return '${h}h ${m}m';
  }

  static String _editHoursText(double hours) {
    final totalMinutes = (hours * 60).round();
    final preciseHours = totalMinutes / 60.0;
    if (preciseHours == preciseHours.truncate()) {
      return preciseHours.toInt().toString();
    }
    var text = preciseHours.toStringAsFixed(4);
    while (text.endsWith('0')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.endsWith('.')) text = text.substring(0, text.length - 1);
    return text;
  }

  Future<void> _pickHours() async {
    final currentHours = double.tryParse(_hoursController.text.trim()) ?? 0.0;
    final hours = await DurationPickerSheet.pickHours(
      context,
      initialHours: currentHours,
    );
    if (hours != null) {
      setState(() => _hoursController.text = _editHoursText(hours));
    }
  }

  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProjectProvider>().fetchProjects();
      _applySmartSuggestions();
    });
    _descriptionController.addListener(() {
      setState(() {});
    });
  }

  void _applySmartSuggestions() {
    final tsProvider = context.read<TimesheetProvider>();
    final suggestions = tsProvider.getFavoriteProjectAndTask();

    if (suggestions != null && mounted) {
      setState(() {
        _selectedProjectId = suggestions['projectId'];
        _selectedProjectName = suggestions['projectName'];
        _selectedTaskId = suggestions['taskId'];
        _selectedTaskName = suggestions['taskName'];
      });

      if (_selectedProjectId != null) {
        _loadTasks(_selectedProjectId!);
      }
    }
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _hoursController.dispose();
    _animController.dispose();
    super.dispose();
  }

  Future<void> _loadTasks(int projectId) async {
    setState(() => _isLoadingTasks = true);
    final tasks =
    await context.read<TaskProvider>().fetchTasksForLookup(projectId);
    if (mounted) {
      setState(() {
        _tasks = tasks;
        _isLoadingTasks = false;
        // Only reset task if the current one isn't in the new list
        if (_selectedTaskId != null && !tasks.any((t) => t['id'] == _selectedTaskId)) {
          _selectedTaskId = null;
          _selectedTaskName = null;
        }
      });
    }
  }

  Future<void> _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: ColorConstants.primaryRed,
              surface: Theme.of(context).scaffoldBackgroundColor,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _quickSave() async {
    if (_selectedProjectId == null) {
      CustomSnackbar.showWarning(context, 'Please select a project');
      return;
    }
    final hours = double.tryParse(_hoursController.text);
    if (hours == null || hours < 1 / 60) {
      CustomSnackbar.showWarning(context, 'Duration must be at least 1 minute');
      return;
    }

    setState(() => _isSaving = true);

    final provider = context.read<TimesheetProvider>();
    final closeSaving = SavingDialog.show(
      context,
      title: 'Logging time...',
      message: 'Please wait while we save your timesheet.',
    );
    final bool success;
    try {
      success = await provider.quickLog(
        projectId: _selectedProjectId!,
        taskId: _selectedTaskId,
        hours: hours,
        description: _descriptionController.text,
        projectName: _selectedProjectName,
        taskName: _selectedTaskName,
        date: _date,
      );
    } finally {
      closeSaving();
    }

    if (!mounted) return;
    showTimesheetSaveFeedback(context, provider);
    if (success) {
      // Keep the button in its loading state until the screen closes,
      // so it never flashes back to the enabled colour.
      Navigator.pop(context);
    } else {
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final projectProvider = context.watch<ProjectProvider>();

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        title: Text(
          'Quick Log',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        leading: IconButton(
          icon: Icon(Icons.close_rounded,
              color: isDark ? Colors.white : Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: FadeTransition(
        opacity: _fadeAnim,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // ── Duration ─────────────────────────────────────────────────────
            MoboSectionCard(
              isDark: isDark,
              title: 'Duration',
              icon: HugeIcons.strokeRoundedClock01,
              children: [
                _buildHoursInput(isDark),
                const SizedBox(height: 12),
                Row(
                  children: [0.5, 1.0, 2.0, 4.0, 8.0]
                      .map((h) => Expanded(
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 3),
                              child: _buildPresetButton(h, isDark),
                            ),
                          ))
                      .toList(),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ── Project & Task ────────────────────────────────────────────────
            MoboSectionCard(
              isDark: isDark,
              title: 'Project Details',
              icon: HugeIcons.strokeRoundedFolderOpen,
              children: [
                _buildProjectDropdown(projectProvider, isDark),
                if (_selectedProjectId != null) ...[
                  const SizedBox(height: 12),
                  _buildTaskDropdown(isDark),
                ],
              ],
            ),
            const SizedBox(height: 16),

            // ── Date ─────────────────────────────────────────────────────────
            MoboSectionCard(
              isDark: isDark,
              title: 'Date',
              icon: HugeIcons.strokeRoundedCalendar03,
              children: [
                _buildDateSelector(isDark),
              ],
            ),
            const SizedBox(height: 16),

            // ── Description ───────────────────────────────────────────────────
            MoboSectionCard(
              isDark: isDark,
              title: 'Description',
              icon: HugeIcons.strokeRoundedNote01,
              children: [
                _buildDescriptionField(isDark),
              ],
            ),
            const SizedBox(height: 24),

            // ── Log button ────────────────────────────────────────────────────
            SizedBox(
              height: 56,
              child: ElevatedButton(
                onPressed: _canQuickLog ? _quickSave : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: ColorConstants.primaryRed,
                  // Full Mobo colour while saving (spinner + "Saving…" on top).
                  disabledBackgroundColor: _isSaving
                      ? ColorConstants.primaryRed
                      : ColorConstants.primaryRed.withValues(alpha: 0.4),
                  foregroundColor: Colors.white,
                  disabledForegroundColor:
                      _isSaving ? Colors.white : Colors.white70,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  elevation: 4,
                  shadowColor:
                      ColorConstants.primaryRed.withValues(alpha: 0.4),
                ),
                child: _isSaving
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2.5),
                          ),
                          SizedBox(width: 12),
                          Text('Saving…',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1)),
                        ],
                      )
                    : const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.flash_on_rounded, size: 22),
                          SizedBox(width: 8),
                          Text('LOG TIME',
                              style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1)),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHoursInput(bool isDark) {
    return GestureDetector(
      onTap: _pickHours,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[850] : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            const HugeIcon(
              icon: HugeIcons.strokeRoundedClock01,
              color: ColorConstants.primaryRed,
              size: 24,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                _liveFormattedHours,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
            HugeIcon(icon: HugeIcons.strokeRoundedArrowDown01, size: 18, color: isDark ? Colors.white38 : Colors.black38),
          ],
        ),
      ),
    );
  }

  Widget _buildPresetButton(double hours, bool isDark) {
    final currentHours = double.tryParse(_hoursController.text) ?? 0;
    final isSelected = (currentHours - hours).abs() < 0.01;
    return GestureDetector(
      onTap: () => setState(() => _hoursController.text = hours.toString()),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? ColorConstants.primaryRed
              : (isDark ? Colors.grey[850] : Colors.grey[100]),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Center(
          child: Text(
            '${hours}h',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: isSelected
                  ? Colors.white
                  : (isDark ? Colors.white70 : Colors.black54),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProjectDropdown(ProjectProvider provider, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: DropdownButtonFormField2<int>(
        iconStyleData: IconStyleData(
        icon: HugeIcon(icon: HugeIcons.strokeRoundedArrowDown01, size: 18, color: isDark ? Colors.grey[400]! : Colors.grey[600]!),
        iconSize: 18,
      ),
        buttonStyleData: const ButtonStyleData(padding: EdgeInsets.only(right: 8)),
        menuItemStyleData: MoboDropdownMenu.itemStyle,
        dropdownStyleData: DropdownStyleData(
          maxHeight: 350,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Colors.white,
          ),
        ),
        alignment: AlignmentDirectional.bottomStart,
        value: _selectedProjectId,
        decoration: const InputDecoration(
          icon: Icon(Icons.folder_outlined,
              color: ColorConstants.primaryRed, size: 22),
          labelText: 'Select Project',
          border: InputBorder.none,
        ),
        isExpanded: true,
        items: () {
          final items = provider.projects
              .map((p) => DropdownMenuItem(
              value: p.id,
              child: Text(
                p.displayName,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              )))
              .toList();
          
          // Safety: If selected ID is not in the list (e.g. from favorites but not loaded yet),
          // add a placeholder to prevent DropdownButton crash.
          if (_selectedProjectId != null && !provider.projects.any((p) => p.id == _selectedProjectId)) {
            items.add(DropdownMenuItem(
              value: _selectedProjectId,
              child: Text(
                _selectedProjectName ?? 'Selected Project',
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ));
          }
          return items;
        }(),
        onChanged: (val) {
          if (val != null) {
            final project = provider.projects.firstWhere((p) => p.id == val);
            setState(() {
              _selectedProjectId = val;
              _selectedProjectName = project.displayName;
            });
            _loadTasks(val);
          }
        },
      ),
    );
  }

  Widget _buildTaskDropdown(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: _isLoadingTasks
          ? const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      )
          : DropdownButtonFormField2<int>(
        iconStyleData: IconStyleData(
        icon: HugeIcon(icon: HugeIcons.strokeRoundedArrowDown01, size: 18, color: isDark ? Colors.grey[400]! : Colors.grey[600]!),
        iconSize: 18,
      ),
        buttonStyleData: const ButtonStyleData(padding: EdgeInsets.only(right: 8)),
        menuItemStyleData: MoboDropdownMenu.itemStyle,
        dropdownStyleData: DropdownStyleData(
          maxHeight: 350,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            color: Colors.white,
          ),
        ),
        alignment: AlignmentDirectional.bottomStart,
        value: _selectedTaskId,
        decoration: const InputDecoration(
          icon: Icon(Icons.assignment_outlined,
              color: ColorConstants.primaryRed, size: 22),
          labelText: 'Select Task',
          border: InputBorder.none,
        ),
        isExpanded: true,
        items: () {
          final items = _tasks
              .map((t) => DropdownMenuItem<int>(
            value: t['id'],
            child: Text(
              t['name'],
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ))
              .toList();

          // Safety: If selected ID is not in the list, add a placeholder
          if (_selectedTaskId != null && !_tasks.any((t) => t['id'] == _selectedTaskId)) {
            items.add(DropdownMenuItem<int>(
              value: _selectedTaskId,
              child: Text(
                _selectedTaskName ?? 'Selected Task',
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ));
          }
          return items;
        }(),
        onChanged: (val) {
          setState(() {
            _selectedTaskId = val;
            if (val != null) {
              final task = _tasks.firstWhere((t) => t['id'] == val);
              _selectedTaskName = task['name'];
            }
          });
        },
      ),
    );
  }

  Widget _buildDateSelector(bool isDark) {
    return GestureDetector(
      onTap: _selectDate,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[850] : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            HugeIcon(
                icon: HugeIcons.strokeRoundedCalendar03,
                color: isDark ? Colors.grey[400]! : Colors.grey[600]!,
                size: 20),
            const SizedBox(width: 12),
            Text(
              DateFormat('EEEE, MMM dd, yyyy').format(_date),
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 15,
              ),
            ),
            const Spacer(),
            HugeIcon(
              icon: HugeIcons.strokeRoundedArrowDown01,
              size: 18,
              color: isDark ? Colors.grey[400]! : Colors.grey[600]!,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDescriptionField(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: _descriptionController,
        maxLines: 6,
        decoration: InputDecoration(
          hintText: 'What did you work on?',
          border: InputBorder.none,
          icon: const Icon(Icons.edit_note_rounded,
              color: ColorConstants.primaryRed, size: 24),
          suffixIcon: VoiceDictationWidget(controller: _descriptionController),
        ),
        style: TextStyle(color: isDark ? Colors.white : Colors.black87),
      ),
    );
  }
}
