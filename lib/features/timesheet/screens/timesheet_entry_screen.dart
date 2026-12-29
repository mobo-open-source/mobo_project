import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:mobo_project/core/widgets/voice_dictation_widget.dart';
import 'package:mobo_project/core/widgets/mobo_button.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_form_field.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_search_dropdown_field.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_date_field.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_section_card.dart';
import 'package:mobo_project/core/config/app_colors.dart';
import 'package:mobo_project/core/shared/widgets/dialogs/mobo_discard_dialog.dart';
import 'package:mobo_project/core/shared/widgets/dialogs/saving_dialog.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import 'package:mobo_project/core/shared/widgets/pickers/duration_picker_sheet.dart';
import '../provider/timesheet_provider.dart';
import '../model/timesheet_model.dart';
import '../../project/model/project_model.dart';
import '../../project/provider/project_provider.dart';
import '../../project/provider/task_provider.dart';
import '../utils/timesheet_save_feedback.dart';

/// Form for creating a timesheet entry, or editing one when [timesheet] is given: project, task,
/// description, date, duration and status.
class TimesheetEntryScreen extends StatefulWidget {
  /// Entry to edit; null to create a new one.
  final TimesheetModel? timesheet;
  /// Pre-fill the description field, e.g. from a voice-captured phrase.
  final String? initialDescription;
  const TimesheetEntryScreen({super.key, this.timesheet, this.initialDescription});

  @override
  State<TimesheetEntryScreen> createState() => _TimesheetEntryScreenState();
}

/// State for [TimesheetEntryScreen]; manages the form fields, task loading and save.
class _TimesheetEntryScreenState extends State<TimesheetEntryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descriptionController = TextEditingController();
  final _hoursController = TextEditingController();
  // Read-only display controller for the tappable Hours field — shows the
  // "Xh Ym" formatted text while `_hoursController` keeps the raw decimal
  // string used for parsing/persisting (`unit_amount`).
  final _hoursDisplayController = TextEditingController();

  DateTime _date = DateTime.now();
  int? _selectedProjectId;
  int? _selectedTaskId;
  String _selectedStatus = 'ongoing';

  List<Map<String, dynamic>> _tasks = [];
  bool _isLoadingTasks = false;
  bool _isSaving = false;

  // Token to discard stale task fetches when the user switches projects
  // before the previous fetch has resolved.
  int _taskFetchToken = 0;

  bool get _canSubmit {
    if (_isSaving) return false;
    // Minimum 1 minute — anything smaller isn't a meaningful timesheet entry.
    final hoursValid = (double.tryParse(_hoursController.text) ?? 0) >= 1 / 60;
    if (widget.timesheet != null) {
      // Edit mode: hours must still be valid, and something must actually
      // be different from what was loaded — otherwise Save stayed enabled
      // the instant the screen opened, before any edit was made.
      return hoursValid && _hasChanges;
    }
    return _selectedProjectId != null &&
        hoursValid &&
        _descriptionController.text.trim().isNotEmpty;
  }

  bool get _hasChanges {
    if (widget.timesheet == null) {
      return _descriptionController.text.trim().isNotEmpty ||
          _hoursController.text.trim().isNotEmpty ||
          _selectedProjectId != null ||
          _selectedTaskId != null;
    }
    final ts = widget.timesheet!;
    final origDateStr =
        DateFormat('yyyy-MM-dd').format(ts.date);
    final currDateStr = DateFormat('yyyy-MM-dd').format(_date);
    return _descriptionController.text != ts.name ||
        _hoursController.text != ts.unitAmount.toString() ||
        _selectedProjectId != ts.projectId ||
        _selectedTaskId != ts.taskId ||
        _selectedStatus != ts.status ||
        currDateStr != origDateStr;
  }

  Future<void> _pickHours() async {
    final currentHours = double.tryParse(_hoursController.text.trim()) ?? 0.0;
    final hours = await DurationPickerSheet.pickHours(
      context,
      initialHours: currentHours,
    );
    if (hours != null) {
      setState(() {
        _hoursController.text = _editHoursText(hours);
        _hoursDisplayController.text = _liveFormattedHours;
      });
    }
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

  Future<void> _handleBackPress() async {
    if (!_hasChanges) {
      Navigator.pop(context);
      return;
    }
    final leave = await MoboDiscardDialog.show(context: context);
    if (leave && mounted) Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialDescription != null && widget.timesheet == null) {
      _descriptionController.text = widget.initialDescription!;
    }
    if (widget.timesheet != null) {
      _descriptionController.text = widget.timesheet!.name;
      _hoursController.text = widget.timesheet!.unitAmount.toString();
      _date = widget.timesheet!.date;
      _selectedProjectId = widget.timesheet!.projectId;
      _selectedTaskId = widget.timesheet!.taskId;
      _selectedStatus = widget.timesheet!.status;
      if (_selectedProjectId != null) {
        _loadTasks(_selectedProjectId!, preserveSelection: true);
      }
    }
    _hoursDisplayController.text = _liveFormattedHours;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<ProjectProvider>().fetchProjects();
    });
    _descriptionController.addListener(() => setState(() {}));
    _hoursController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _descriptionController.dispose();
    _hoursController.dispose();
    _hoursDisplayController.dispose();
    super.dispose();
  }

  Future<void> _loadTasks(int projectId, {bool preserveSelection = false}) async {
    final token = ++_taskFetchToken;
    setState(() {
      // Clear immediately so the dropdown can't show the previous project's
      // tasks while the new fetch is in flight. Skip when preserving the
      // selection (initial load for editing a timesheet) to avoid leaving
      // DropdownButton2 with a value that has no matching item.
      if (!preserveSelection) {
        _selectedTaskId = null;
        _tasks = [];
      }
      _isLoadingTasks = true;
    });

    final tasks = await context.read<TaskProvider>().fetchTasksForLookup(projectId);

    // If another _loadTasks call started after this one (user switched
    // project quickly), ignore this stale response.
    if (!mounted || token != _taskFetchToken) return;

    setState(() {
      _tasks = tasks;
      _isLoadingTasks = false;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _selectedProjectId == null) {
      CustomSnackbar.showWarning(context, 'Please fill all required fields');
      return;
    }
    // Drop focus so the keyboard can't keep typing into a field mid-save.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _isSaving = true);

    String? projectName;
    String? taskName;

    try {
      projectName = context
          .read<ProjectProvider>()
          .projects
          .firstWhere((p) => p.id == _selectedProjectId)
          .displayName;
      if (_selectedTaskId != null) {
        taskName = _tasks.firstWhere((t) => t['id'] == _selectedTaskId)['name'];
      }
    } catch (_) {}

    final provider = context.read<TimesheetProvider>();
    bool success = false;
    final closeSaving = SavingDialog.show(
      context,
      title: widget.timesheet != null ? 'Saving timesheet...' : 'Logging time...',
      message: 'Please wait while we save your timesheet.',
    );

    try {
    if (widget.timesheet != null) {
      success = await provider.updateTimesheet(
        widget.timesheet!.id,
        {
          'project_id': _selectedProjectId,
          'task_id': _selectedTaskId,
          'unit_amount': double.parse(_hoursController.text),
          'name': _descriptionController.text,
          'date': DateFormat('yyyy-MM-dd').format(_date),
          'status': _selectedStatus,
        },
      );
    } else {
      success = await provider.quickLog(
        projectId: _selectedProjectId!,
        taskId: _selectedTaskId,
        hours: double.parse(_hoursController.text),
        description: _descriptionController.text,
        projectName: projectName,
        taskName: taskName,
        date: _date,
        status: _selectedStatus,
      );
    }
    } finally {
      closeSaving();
    }

    if (!mounted) return;
    // On success stay in the loading state until the screen closes.
    if (!success) setState(() => _isSaving = false);
    // Success / queued-offline / error snackbar for what actually happened.
    showTimesheetSaveFeedback(
      context,
      provider,
      isUpdate: widget.timesheet != null,
    );
    if (success) {
      if (widget.timesheet == null) {
        provider.fetchTimesheets(forceRefresh: true);
      }
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final projectProvider = context.watch<ProjectProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor =
        isDark ? AppColors.scaffoldDark : const Color(0xFFFAFAFA);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _handleBackPress();
      },
      child: Scaffold(
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        centerTitle: false,
        title: Text(
          widget.timesheet != null ? 'Edit Timesheet' : 'Add Timesheet',
          style: GoogleFonts.manrope(
            fontSize: 22,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
        leading: MoboBackButton(onPressed: _handleBackPress),
        titleSpacing: 4,
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final hPad = constraints.maxWidth > 600
                      ? 32.0
                      : constraints.maxWidth < 360
                          ? 16.0
                          : 20.0;
                  final bottomPad =
                      MediaQuery.paddingOf(context).bottom + 20;
                  return SingleChildScrollView(
                    padding:
                        EdgeInsets.fromLTRB(hPad, 20, hPad, bottomPad),
                    child: Center(
                      child: ConstrainedBox(
                        constraints:
                            const BoxConstraints(maxWidth: 700),
                        // Fields are locked while the save runs; the scroll view
                        // above stays live so the form can still be scrolled.
                        child: IgnorePointer(
                          ignoring: _isSaving,
                          child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // ── Project & Task ────────────────────────────
                            MoboSectionCard(
                              isDark: isDark,
                              title: 'Project Details',
                              icon: HugeIcons.strokeRoundedFolderOpen,
                              children: [
                                MoboSearchDropdownField<ProjectModel>(
                                  label: 'Project',
                                  isRequired: true,
                                  items: projectProvider.projects,
                                  displayText: (p) => p.displayName,
                                  selectedItem: projectProvider.projects
                                      .where((p) =>
                                          p.id == _selectedProjectId)
                                      .firstOrNull,
                                  compareFn: (a, b) => a.id == b.id,
                                  hintText: 'Select project',
                                  searchHint: 'Search project...',
                                  isDark: isDark,
                                  onChanged: (proj) {
                                    if (proj != null) {
                                      setState(() =>
                                          _selectedProjectId = proj.id);
                                      _loadTasks(proj.id);
                                    }
                                  },
                                ),
                                const SizedBox(height: 16),
                                MoboSearchDropdownField<
                                    Map<String, dynamic>>(
                                  label: 'Task',
                                  items: _tasks,
                                  displayText: (t) =>
                                      (t['name'] as String?) ?? '',
                                  selectedItem: _tasks
                                      .where((t) =>
                                          t['id'] == _selectedTaskId)
                                      .firstOrNull,
                                  compareFn: (a, b) =>
                                      a['id'] == b['id'],
                                  hintText: 'Select task',
                                  searchHint: 'Search task...',
                                  isLoading: _isLoadingTasks,
                                  isDark: isDark,
                                  onChanged: (task) => setState(() =>
                                      _selectedTaskId =
                                          task?['id'] as int?),
                                ),
                              ],
                            ),
                            const SizedBox(height: 20),

                            // ── Time & Date ───────────────────────────────
                            MoboSectionCard(
                              isDark: isDark,
                              title: 'Time & Date',
                              icon: HugeIcons.strokeRoundedClock01,
                              children: [
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: MoboFormField(
                                        label: 'Hours',
                                        isRequired: true,
                                        controller: _hoursDisplayController,
                                        hintText: '0.0',
                                        isDark: isDark,
                                        prefixIcon: HugeIcons
                                            .strokeRoundedClock01,
                                        readOnly: true,
                                        onTap: _pickHours,
                                        validator: (_) =>
                                            (double.tryParse(
                                                        _hoursController
                                                            .text) ??
                                                    0) >
                                                0
                                                ? null
                                                : 'Enter a valid duration',
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      flex: 4,
                                      child: MoboDateField(
                                        label: 'Date',
                                        value: _date,
                                        onChanged: (d) => setState(
                                            () => _date = d ?? _date),
                                        isDark: isDark,
                                      ),
                                    ),
                                  ],
                                ),
                                if (TimesheetProvider
                                    .statusFieldSupported) ...[
                                  const SizedBox(height: 16),
                                  MoboSearchDropdownField<String>(
                                    label: 'Status',
                                    items: TimesheetModel
                                        .statusLabels.keys
                                        .toList(),
                                    displayText: (s) =>
                                        TimesheetModel
                                            .statusLabels[s] ??
                                        s,
                                    selectedItem: _selectedStatus,
                                    hintText: 'Select status',
                                    showSearch: false,
                                    isDark: isDark,
                                    onChanged: (val) {
                                      if (val != null) {
                                        setState(
                                            () => _selectedStatus = val);
                                      }
                                    },
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 20),

                            // ── Description ───────────────────────────────
                            MoboSectionCard(
                              isDark: isDark,
                              title: 'Description',
                              icon: HugeIcons.strokeRoundedNote01,
                              children: [
                                MoboFormField(
                                  label: 'What did you work on?',
                                  isRequired: true,
                                  controller: _descriptionController,
                                  hintText: 'Describe your task...',
                                  isDark: isDark,
                                  maxLines: 6,
                                  validator: (val) =>
                                      val == null || val.trim().isEmpty
                                          ? 'Required'
                                          : null,
                                  suffixWidget: VoiceDictationWidget(
                                    controller: _descriptionController,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 24),
                          ],
                        ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            _buildBottomActionBar(isDark),
          ],
        ),
      ),
    )); // Scaffold + PopScope
  }

  Widget _buildBottomActionBar(bool isDark) {
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: 16 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[850] : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: MoboButton.primary(
        label: _isSaving
            ? (widget.timesheet != null ? 'Saving...' : 'Logging...')
            : (widget.timesheet != null ? 'Save Changes' : 'Log Time'),
        leadingIcon: widget.timesheet != null
            ? HugeIcons.strokeRoundedFloppyDisk
            : HugeIcons.strokeRoundedTimer01,
        isLoading: _isSaving,
        onPressed: _canSubmit ? _save : null,
      ),
    );
  }
}
