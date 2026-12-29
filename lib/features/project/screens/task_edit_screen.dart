import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:mobo_project/core/shared/widgets/shimmer_loading.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/widgets/mobo_button.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_form_field.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_search_dropdown_field.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_date_field.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_priority_field.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_section_card.dart';
import 'package:mobo_project/core/shared/widgets/dialogs/mobo_discard_dialog.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import '../model/task_model.dart';
import '../model/project_model.dart';
import '../provider/task_provider.dart';
import '../provider/project_provider.dart';
import '../widgets/multi_select_tags_dropdown.dart';
import '../widgets/attachment_widget.dart';

/// Form for creating a task, or editing [task] when one is given (name, project,
/// stage, assignees, tags, deadline, priority, description and attachments).
class TaskEditScreen extends StatefulWidget {
  /// Project the task belongs to; when set, the project picker is limited to it.
  final ProjectModel? project;
  /// Task to edit; null to create a new one.
  final TaskModel? task;
  /// Project id to preselect when creating a task.
  final int? initialProjectId;
  /// Stage id to preselect when creating a task.
  final int? initialStageId;
  /// Pre-fill the task name, e.g. from a voice-captured phrase.
  final String? initialName;

  const TaskEditScreen({
    super.key,
    this.project,
    this.task,
    this.initialProjectId,
    this.initialStageId,
    this.initialName,
  });

  @override
  State<TaskEditScreen> createState() => _TaskEditScreenState();
}

class _TaskEditScreenState extends State<TaskEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _attachmentKey = GlobalKey<AttachmentWidgetState>();
  int _attachmentCount = 0;
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();

  DateTime? _deadline;
  int? _selectedProjectId;
  int? _selectedStageId;
  List<int> _selectedUserIds = [];
  List<Map<String, dynamic>> _selectedUserItems = [];
  List<int> _selectedTagIds = [];
  List<Map<String, dynamic>> _selectedTagItems = [];
  int _priority = 0;
  List<Map<String, String>> _localAttachments = [];

  List<Map<String, dynamic>> _projects = [];
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _tags = [];
  bool _isInitialLoading = true;
  bool _isSaving = false;
  String? _nameError;
  String? _assigneeError;

  bool get _hasChanges {
    if (widget.task == null) {
      return _nameController.text.trim().isNotEmpty ||
          _selectedProjectId != null ||
          _selectedUserIds.isNotEmpty ||
          _deadline != null ||
          _selectedTagIds.isNotEmpty ||
          _descriptionController.text.trim().isNotEmpty ||
          _localAttachments.isNotEmpty;
    }
    final task = widget.task!;
    final originalDesc = _stripHtml(task.description ?? '');
    final sortedUserIds = List<int>.from(_selectedUserIds)..sort();
    final sortedOrigUserIds = List<int>.from(task.userIds)..sort();
    final sortedTagIds = List<int>.from(_selectedTagIds)..sort();
    final sortedOrigTagIds = task.tags.map((t) => t.id).toList()..sort();
    return _nameController.text != task.name ||
        _descriptionController.text != originalDesc ||
        _selectedProjectId != task.projectId ||
        _priority != task.priority ||
        _deadline?.toIso8601String().split('T')[0] !=
            task.dateDeadline?.toIso8601String().split('T')[0] ||
        !listEquals(sortedUserIds, sortedOrigUserIds) ||
        !listEquals(sortedTagIds, sortedOrigTagIds) ||
        _localAttachments.isNotEmpty;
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

    if (widget.initialName != null && widget.task == null) {
      _nameController.text = widget.initialName!;
    }
    if (widget.task != null) {
      _nameController.text = widget.task!.name;
      _descriptionController.text = _stripHtml(widget.task!.description ?? '');
      _deadline = widget.task!.dateDeadline;
      _selectedProjectId = widget.task!.projectId;
      _selectedStageId = widget.task!.stageId;
      _selectedUserIds = List<int>.from(widget.task!.userIds);
      _priority = widget.task!.priority;
      _selectedTagIds = widget.task!.tags.map((t) => t.id).toList();
    } else {
      _selectedProjectId = widget.project?.id ?? widget.initialProjectId;
      _selectedStageId = widget.initialStageId;
    }
    _loadLookups();
  }

  Future<void> _loadLookups() async {
    final taskProvider = context.read<TaskProvider>();
    final projectProvider = context.read<ProjectProvider>();

    final projectList = projectProvider.projects
        .map((p) => {'id': p.id, 'name': p.displayName})
        .toList();

    if (_selectedProjectId != null &&
        !projectList.any((p) => p['id'] == _selectedProjectId)) {
      if (widget.project != null) {
        projectList
            .add({'id': widget.project!.id, 'name': widget.project!.displayName});
      } else {
        final p = projectProvider.projects.firstWhere(
          (p) => p.id == _selectedProjectId,
          orElse: () => ProjectModel(
            id: _selectedProjectId!,
            name: 'Selected Project',
            displayName: 'Selected Project',
          ),
        );
        projectList.add({'id': p.id, 'name': p.displayName});
      }
    }

    final users = await taskProvider.fetchUsers();
    final tags = await taskProvider.fetchTags();

    if (mounted) {
      setState(() {
        _projects = projectList;
        _users = users;
        _selectedUserItems =
            users.where((u) => _selectedUserIds.contains(u['id'])).toList();
        _tags = tags;
        _selectedTagItems =
            tags.where((t) => _selectedTagIds.contains(t['id'])).toList();
        _isInitialLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  String _stripHtml(String html) {
    if (html.isEmpty) return '';
    final exp = RegExp(r"<[^>]*>", multiLine: true, caseSensitive: false);
    return html.replaceAll(exp, '').trim();
  }

  Future<void> _saveTask() async {
    // Don't double-fire if we're already mid-save.
    if (_isSaving) return;
    // Item 13: drive the title validation manually so we can show the
    // warning text outside the input box rather than inside it. We don't
    // also call _formKey.currentState!.validate() — no TextFormField on
    // this screen has a validator, so it would just be an extra failure
    // surface if one ever gets added with a noisy first-run return.
    final nameInvalid = _nameController.text.trim().isEmpty;
    final assigneeInvalid = _selectedUserIds.isEmpty;
    setState(() {
      _nameError = nameInvalid ? 'Task title is required' : null;
      _assigneeError = assigneeInvalid ? 'At least one assignee is required' : null;
    });
    if (nameInvalid || assigneeInvalid) return;

    // Dismiss the keyboard before we kick off the async save — keeps the
    // bottom action bar visible while the spinner runs.
    FocusManager.instance.primaryFocus?.unfocus();

    setState(() => _isSaving = true);

    final values = <String, dynamic>{};
    
    if (widget.task == null) {
      // Create mode: send all fields
      values.addAll({
        'name': _nameController.text,
        'description': _descriptionController.text,
        'date_deadline': _deadline != null
            ? DateFormat('yyyy-MM-dd').format(_deadline!)
            : false,
        'project_id': _selectedProjectId ?? false,
        'stage_id': _selectedStageId ?? false,
        'user_ids': [
          [6, 0, _selectedUserIds]
        ],
        'tag_ids': [
          [6, 0, _selectedTagIds]
        ],
        'priority': _priority.toString(),
      });
    } else {
      // Update mode: only send changed fields
      final task = widget.task!;
      
      if (_nameController.text != task.name) {
        values['name'] = _nameController.text;
      }
      
      final currentDesc = _stripHtml(task.description ?? '');
      if (_descriptionController.text != currentDesc) {
        values['description'] = _descriptionController.text;
      }
      
      final newDeadlineStr = _deadline != null ? DateFormat('yyyy-MM-dd').format(_deadline!) : false;
      final oldDeadlineStr = task.dateDeadline != null ? DateFormat('yyyy-MM-dd').format(task.dateDeadline!) : false;
      if (newDeadlineStr != oldDeadlineStr) {
        values['date_deadline'] = newDeadlineStr;
      }
      
      if (_selectedProjectId != task.projectId) {
        values['project_id'] = _selectedProjectId ?? false;
      }
      
      if (_selectedStageId != task.stageId) {
        values['stage_id'] = _selectedStageId ?? false;
      }
      
      if (!listEquals(List.from(_selectedUserIds)..sort(), List.from(task.userIds)..sort())) {
         values['user_ids'] = [[6, 0, _selectedUserIds]];
      }
      
      final taskTagIds = task.tags.map((t) => t.id).toList();
      if (!listEquals(List.from(_selectedTagIds)..sort(), List.from(taskTagIds)..sort())) {
         values['tag_ids'] = [[6, 0, _selectedTagIds]];
      }
      
      if (_priority != task.priority) {
        values['priority'] = _priority.toString();
      }

      if (values.isEmpty && _localAttachments.isEmpty) {
        // No changes to save
        setState(() => _isSaving = false);
        Navigator.pop(context);
        return;
      }
    }

    final provider = context.read<TaskProvider>();
    int? newTaskId;
    TaskModel? updatedTask;
    bool success = false;

    if (widget.task == null) {
      newTaskId = await provider.createTask(values);
      success = newTaskId != null;
      if (newTaskId != null && _localAttachments.isNotEmpty) {
        // Upload each locally selected attachment to the newly created task
        for (final att in _localAttachments) {
          await provider.uploadAttachment(
            newTaskId,
            att['name']!,
            att['datas']!,
          );
        }
      }
    } else {
      if (values.isNotEmpty) {
        updatedTask = await provider.updateTask(widget.task!.id, values);
        success = updatedTask != null;
      } else {
        success = true;
        updatedTask = widget.task;
      }

      if (success && _localAttachments.isNotEmpty) {
        for (final att in _localAttachments) {
          final uploadSuccess = await provider.uploadAttachment(
            widget.task!.id,
            att['name']!,
            att['datas']!,
          );
          if (!uploadSuccess) {
            success = false;
          }
        }
        if (success) {
          updatedTask = await provider.fetchTaskById(widget.task!.id);
        }
      }
    }

    if (mounted) {
      setState(() => _isSaving = false);
      if (success) {
        // Show snackbar BEFORE popping so the parent scaffold receives it.
        CustomSnackbar.showSuccess(
          context,
          widget.task == null ? 'Task Created!' : 'Task Updated!',
        );
        Navigator.pop(context, widget.task == null ? true : updatedTask);
      } else {
        CustomSnackbar.showError(context, provider.errorMessage ?? 'Failed to save task');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = Theme.of(context).scaffoldBackgroundColor;

    if (_isInitialLoading) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: backgroundColor,
          elevation: 0,
          leading: IconButton(
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedCancel01,
              color: isDark ? Colors.white : Colors.black,
              size: 22,
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            widget.task == null ? 'New Task' : 'Edit Task',
            style: GoogleFonts.manrope(fontWeight: FontWeight.w600),
          ),
        ),
        body: ShimmerLoading(
          isDark: isDark,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // "Task Information" card: title field, project dropdown,
                // assignees field, priority row (label + 3 stars).
                _shimmerSectionCard(
                  children: [
                    ShimmerLoading.formField(),
                    ShimmerLoading.formField(),
                    ShimmerLoading.formField(),
                    Row(
                      children: [
                        ShimmerLoading.box(width: 60, height: 14),
                        const Spacer(),
                        ShimmerLoading.box(width: 28, height: 28, radius: 6),
                        const SizedBox(width: 6),
                        ShimmerLoading.box(width: 28, height: 28, radius: 6),
                        const SizedBox(width: 6),
                        ShimmerLoading.box(width: 28, height: 28, radius: 6),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // "Schedule" card: deadline date field, tags field.
                _shimmerSectionCard(
                  children: [
                    ShimmerLoading.formField(),
                    ShimmerLoading.formField(),
                  ],
                ),
                const SizedBox(height: 16),
                // "Notes" card: single multiline details field.
                _shimmerSectionCard(
                  children: [
                    ShimmerLoading.formField(fieldHeight: 110),
                  ],
                ),
                const SizedBox(height: 16),
                // "Attachments" card: add-attachment button placeholder.
                _shimmerSectionCard(
                  children: [
                    ShimmerLoading.box(height: 48, radius: 12),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _handleBackPress();
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.task == null ? 'New Task' : 'Edit Task',
          style: GoogleFonts.manrope(fontWeight: FontWeight.w600),
        ),
        leading: MoboBackButton(onPressed: _handleBackPress),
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
                    padding: EdgeInsets.fromLTRB(
                        hPad, 20, hPad, bottomPad),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 700),
                        // Fields are locked while the save runs; the scroll view
                        // above stays live so the form can still be scrolled.
                        child: IgnorePointer(
                          ignoring: _isSaving,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildTaskDetailsSection(isDark),
                              const SizedBox(height: 8),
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

  Map<String, dynamic>? _findById(List<Map<String, dynamic>> items, int? id) {
    if (id == null) return null;
    for (final item in items) {
      if (item['id'] == id) return Map<String, dynamic>.from(item);
    }
    return null;
  }

  /// Outlined "+ Add" action shown in the Attachments header once at least
  /// one file is attached (the empty state shows the "Upload Image" drop zone).
  Widget _buildAddAttachmentHeaderButton() {
    const primary = ColorConstants.primaryRed;
    return OutlinedButton.icon(
      onPressed: () => _attachmentKey.currentState?.pickAndUpload(),
      icon: const Icon(Icons.add, size: 16),
      label: Text(
        'Add',
        style: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: primary,
        side: const BorderSide(color: primary, width: 1.2),
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  /// Mirrors MoboSectionCard's chrome (radius:16, header row fontSize:16
  /// padded fromLTRB(18,16,18,14), 1px divider, content padding:all:20) so
  /// the loading skeleton lines up with the real "Task Information" /
  /// "Schedule" / "Notes" / "Attachments" cards.
  Widget _shimmerSectionCard({required List<Widget> children}) {
    // Light-mode colours on purpose: the enclosing ShimmerLoading turns white
    // cards into a dark surface in dark mode with a colour filter, so a
    // hand-picked dark colour here would be inverted back to near-white.
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: ShimmerLoading.box(width: 140, height: 16),
          ),
          Divider(
            height: 1,
            color: Colors.grey[200],
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTaskDetailsSection(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Task Information card ─────────────────────────────────────────────
        MoboSectionCard(
          isDark: isDark,
          title: 'Task Information',
          children: [
            MoboFormField(
              label: 'Task Title',
              isRequired: true,
              controller: _nameController,
              hintText: 'Enter task title',
              isDark: isDark,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _saveTask(),
              onChanged: (_) {
                if (_nameError != null &&
                    _nameController.text.trim().isNotEmpty) {
                  setState(() => _nameError = null);
                }
              },
            ),
            if (_nameError != null) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Row(
                  children: [
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedAlert01,
                      size: 14,
                      color: Colors.red[400]!,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _nameError!,
                      style: GoogleFonts.manrope(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.red[400],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            MoboSearchDropdownField<Map<String, dynamic>>(
              label: 'Project',
              hintText: 'Select project',
              items: _projects,
              displayText: (p) => (p['name'] as String?) ?? '',
              selectedItem: _findById(_projects, _selectedProjectId),
              compareFn: (a, b) => a['id'] == b['id'],
              isDark: isDark,
              searchHint: 'Search project...',
              onChanged: (proj) {
                setState(() {
                  _selectedProjectId = proj?['id'] as int?;
                  _selectedStageId   = null;
                });
                if (proj != null) _loadLookups();
              },
            ),
            const SizedBox(height: 16),
            MultiSelectTagsDropdown(
              items: _users,
              initialValue: _selectedUserItems,
              title: 'Select Assignees',
              hintText: 'Select assignees',
              label: 'Assignees',
              isRequired: true,
              onSelectionChanged: (selected) {
                setState(() {
                  _selectedUserItems = selected;
                  _selectedUserIds =
                      selected.map((u) => u['id'] as int).toList();
                  if (_assigneeError != null && selected.isNotEmpty) {
                    _assigneeError = null;
                  }
                });
              },
            ),
            if (_assigneeError != null) ...[
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Row(
                  children: [
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedAlert01,
                      size: 14,
                      color: Colors.red[400]!,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _assigneeError!,
                      style: GoogleFonts.manrope(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.red[400],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            MoboPriorityField(
              label: 'Priority',
              value: _priority,
              isDark: isDark,
              onChanged: (v) => setState(() => _priority = v),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ── Schedule card ─────────────────────────────────────────────────────
        MoboSectionCard(
          isDark: isDark,
          title: 'Schedule',
          children: [
            MoboDateField(
              label: 'Deadline',
              value: _deadline,
              hintText: 'Set date',
              isDark: isDark,
              clearable: true,
              onChanged: (date) => setState(() => _deadline = date),
            ),
            const SizedBox(height: 16),
            MultiSelectTagsDropdown(
              items: _tags,
              initialValue: _selectedTagItems,
              title: 'Select Tags',
              hintText: 'Select tags',
              label: 'Tags',
              onSelectionChanged: (selected) {
                setState(() {
                  _selectedTagItems = selected;
                  _selectedTagIds =
                      selected.map((t) => t['id'] as int).toList();
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ── Notes card ────────────────────────────────────────────────────────
        MoboSectionCard(
          isDark: isDark,
          title: 'Notes',
          children: [
            MoboFormField(
              label: 'Details',
              controller: _descriptionController,
              hintText: 'Add details about this task...',
              isDark: isDark,
              maxLines: 6,
            ),
          ],
        ),
        // ── Attachments ──────────────────────────────────────────────────────
        const SizedBox(height: 16),
        MoboSectionCard(
          isDark: isDark,
          title: 'Attachments',
          // The "Add" action only appears once at least one file is attached.
          trailing: _attachmentCount > 0
              ? _buildAddAttachmentHeaderButton()
              : null,
          children: [
            // Same UI as the task detail page: a dashed "Upload Image" drop
            // zone while empty, then thumbnails with "Add" in the header.
            // Files picked here stay as drafts (uploadOnPick: false) and are
            // sent when the task is saved.
            AttachmentWidget(
              key: _attachmentKey,
              taskId: widget.task?.id,
              showUpload: true,
              showAddTile: false,
              allowDelete: true,
              onCountChanged: (count) {
                if (count != _attachmentCount) {
                  setState(() => _attachmentCount = count);
                }
              },
              onLocalAttachmentsChanged: (attachments) {
                setState(() => _localAttachments = attachments);
              },
              onPickRequested: () => _attachmentKey.currentState?.pickAndUpload(),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBottomActionBar(bool isDark) {
    final screenHeight = MediaQuery.of(context).size.height;
    final vPad = screenHeight < 680 ? 12.0 : 16.0;
    return Container(
      padding: EdgeInsets.fromLTRB(16, vPad, 16, vPad),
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
      child: SafeArea(
        top: false,
        // Listen to both text controllers so the button reacts immediately
        // when the user types — without rebuilding the whole screen on every
        // keystroke. Other state changes (priority, deadline, etc.) come
        // through setState which also triggers a rebuild here.
        child: ListenableBuilder(
          listenable: Listenable.merge([_nameController, _descriptionController]),
          builder: (context, _) {
            final canSubmit = widget.task != null
                ? _hasChanges
                : (_nameController.text.trim().isNotEmpty &&
                    _selectedUserIds.isNotEmpty);
            return MoboButton.primary(
              isLoading: _isSaving,
              leadingIcon:
                  widget.task == null ? HugeIcons.strokeRoundedAdd01 : HugeIcons.strokeRoundedFloppyDisk,
              label: _isSaving
                  ? (widget.task == null ? 'Creating Task...' : 'Saving...')
                  : (widget.task == null ? 'Create Task' : 'Save Changes'),
              onPressed: canSubmit ? _saveTask : null,
            );
          },
        ),
      ),
    );
  }



}
