import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/widgets/mobo_button.dart';
import 'package:mobo_project/core/widgets/mobo_back_button.dart';
import 'package:mobo_project/core/shared/widgets/dialogs/mobo_discard_dialog.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_form_field.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_checkbox_field.dart';
import 'package:mobo_project/core/shared/widgets/forms/mobo_section_card.dart';
import 'package:mobo_project/core/shared/widgets/snackbars/custom_snackbar.dart';
import '../model/project_model.dart';
import '../provider/project_provider.dart';
import '../../../features/profile/providers/profile_provider.dart';
import '../../../features/company/providers/company_provider.dart';

/// Form for creating a project, or editing [project] when one is given
/// (name, alias, timesheet and billable settings).
class ProjectEditScreen extends StatefulWidget {
  /// Project to edit; null to create a new one.
  final ProjectModel? project;
  /// Pre-fill the project name, e.g. from a voice-captured phrase.
  final String? initialName;

  const ProjectEditScreen({
    super.key,
    this.project,
    this.initialName,
  });

  @override
  State<ProjectEditScreen> createState() => _ProjectEditScreenState();
}

class _ProjectEditScreenState extends State<ProjectEditScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _aliasController = TextEditingController();

  bool _allowTimesheets = true;
  bool _allowBillable = false;
  bool _isLoading = false;

  // The project's *actual* current settings, fetched separately since
  // they aren't part of the list-view field set. Null until that fetch
  // resolves (or fails) — while null, the checkboxes can't yet be
  // compared against anything real, so _hasChanges treats them as
  // unchanged rather than risk a false "dirty" flag purely from timing.
  bool? _originalAllowTimesheets;
  bool? _originalAllowBillable;
  String _originalAlias = '';

  bool get _hasChanges {
    if (widget.project == null) {
      return _nameController.text.trim().isNotEmpty ||
          _aliasController.text.trim().isNotEmpty ||
          !_allowTimesheets ||
          _allowBillable;
    }
    final timesheetsChanged = _originalAllowTimesheets != null &&
        _allowTimesheets != _originalAllowTimesheets;
    final billableChanged = _originalAllowBillable != null &&
        _allowBillable != _originalAllowBillable;
    return _nameController.text != widget.project!.name ||
        _aliasController.text != _originalAlias ||
        timesheetsChanged ||
        billableChanged;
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
    if (widget.initialName != null && widget.project == null) {
      _nameController.text = widget.initialName!;
    } else if (widget.project != null) {
      _nameController.text = widget.project!.name;
      // alias_email is the computed full address (e.g.
      // "demo-tasks@company.odoo.com"); this field edits just the local
      // part (alias_name, e.g. "demo-tasks" — see the hint text and what
      // _saveProject actually writes), so strip the domain for display.
      final aliasEmail = widget.project!.aliasEmail;
      if (aliasEmail != null && aliasEmail.isNotEmpty) {
        _originalAlias = aliasEmail.split('@').first;
        _aliasController.text = _originalAlias;
      }
      _loadProjectSettings();
    }
    // Rebuild on every keystroke so the Create button can flip from
    // disabled to enabled the moment the user gives us a project name,
    // and so the Edit button reflects _hasChanges as soon as it changes.
    _nameController.addListener(_onFieldChanged);
    _aliasController.addListener(_onFieldChanged);
  }

  Future<void> _loadProjectSettings() async {
    final settings =
        await context.read<ProjectProvider>().fetchProjectSettings(widget.project!.id);
    if (!mounted) return;
    setState(() {
      // Falls back to the existing hardcoded defaults if the read failed
      // (e.g. this Odoo install has no `allow_billable` field at all) —
      // same behavior as before this fix, just no longer silently
      // overwriting a project's real settings when it *does* succeed.
      _originalAllowTimesheets =
          settings?['allow_timesheets'] as bool? ?? _allowTimesheets;
      _originalAllowBillable =
          settings?['allow_billable'] as bool? ?? _allowBillable;
      _allowTimesheets = _originalAllowTimesheets!;
      _allowBillable = _originalAllowBillable!;
    });
  }

  void _onFieldChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _nameController.removeListener(_onFieldChanged);
    _aliasController.removeListener(_onFieldChanged);
    _nameController.dispose();
    _aliasController.dispose();
    super.dispose();
  }

  Future<void> _saveProject() async {
    if (!_formKey.currentState!.validate()) return;

    final companyId = context.read<CompanyProvider>().selectedCompanyId;
    final profile = context.read<ProfileProvider>();
    final userId = profile.userData?['id'];

    final values = {
      'name': _nameController.text,
      'allow_timesheets': _allowTimesheets,
      'allow_billable': _allowBillable,
      'alias_name': _aliasController.text.isNotEmpty ? _aliasController.text : false,
      'company_id': companyId ?? false,
      'user_id': userId ?? false,
      'privacy_visibility': 'portal',
    };

    // Odoo's project.project model defaults favorite_user_ids to the creator,
    // so a new project always lands starred in the backend. Override on create
    // with an explicit empty m2m so the project starts un-favorited; future
    // favourite-toggle UI can supply its own value here.
    if (widget.project == null) {
      values['favorite_user_ids'] = [
        [6, 0, <int>[]],
      ];
    }

    final provider = context.read<ProjectProvider>();
    // Drop focus so the keyboard can't keep typing into a field mid-save.
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _isLoading = true);

    bool success;
    if (widget.project == null) {
      success = await provider.createProject(values);
    } else {
      success = await provider.updateProject(widget.project!.id, values);
    }

    setState(() => _isLoading = false);

    if (success && mounted) {
      Navigator.pop(context, true);
      CustomSnackbar.showSuccess(
          context,
          widget.project == null
              ? 'Project created successfully'
              : 'Project updated successfully');
    } else if (mounted) {
      final errMsg =
          provider.errorMessage ?? 'Failed to save project. Please try again.';
      CustomSnackbar.showError(context, errMsg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        await _handleBackPress();
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.project == null ? 'New Project' : 'Edit Project',
          style: GoogleFonts.manrope(fontWeight: FontWeight.w600),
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
                          ignoring: _isLoading,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _buildProjectDetailsSection(isDark),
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

  Widget _buildProjectDetailsSection(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Project Information card ──────────────────────────────────────────
        MoboSectionCard(
          isDark: isDark,
          title: 'Project Information',
          icon: HugeIcons.strokeRoundedFolderOpen,
          children: [
            MoboFormField(
              label: 'Project Name',
              isRequired: true,
              controller: _nameController,
              hintText: 'Enter project name',
              isDark: isDark,
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Project name is required' : null,
            ),
            const SizedBox(height: 16),
            MoboFormField(
              label: 'Task Email Alias',
              controller: _aliasController,
              hintText: 'e.g. demo-tasks',
              isDark: isDark,
              prefixIcon: HugeIcons.strokeRoundedMail01,
              textInputAction: TextInputAction.done,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // ── Settings card ─────────────────────────────────────────────────────
        MoboSectionCard(
          isDark: isDark,
          title: 'Settings',
          icon: HugeIcons.strokeRoundedSettings01,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          children: [
            MoboCheckboxField(
              label: 'Timesheets',
              subtitle: 'Log time on project tasks',
              value: _allowTimesheets,
              onChanged: (val) => setState(() => _allowTimesheets = val),
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            MoboCheckboxField(
              label: 'Billable',
              subtitle: 'Enable client invoicing',
              value: _allowBillable,
              onChanged: (val) => setState(() => _allowBillable = val),
              isDark: isDark,
            ),
            const SizedBox(height: 12),
          ],
        ),
      ],
    );
  }

  Widget _buildBottomActionBar(bool isDark) {
    final hasName = _nameController.text.trim().isNotEmpty;
    final isCreate = widget.project == null;
    final canSubmit = hasName && (isCreate || _hasChanges);
    final label = _isLoading
        ? (isCreate ? 'Creating Project...' : 'Saving...')
        : (isCreate ? 'Create Project' : 'Save Changes');

    return Container(
      padding: const EdgeInsets.all(20),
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
        child: MoboButton.primary(
          label: label,
          leadingIcon: isCreate ? HugeIcons.strokeRoundedAdd01 : HugeIcons.strokeRoundedFloppyDisk,
          isLoading: _isLoading,
          loadingLabel: isCreate ? 'Creating…' : 'Saving…',
          onPressed: canSubmit ? _saveProject : null,
        ),
      ),
    );
  }
}
