import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/color_constants.dart';
import '../../../core/widgets/mobo_button.dart';
import '../../project/provider/project_provider.dart';
import '../../project/provider/task_provider.dart';
import '../provider/timesheet_provider.dart';
import '../utils/timesheet_save_feedback.dart';

const _kRed = ColorConstants.primaryRed;
const _kMandatoryRed = ColorConstants.mainRed;

String _fmt(Duration d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes.remainder(60))}:${two(d.inSeconds.remainder(60))}';
}

String _shortDur(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h == 0) return '${m}m';
  if (m == 0) return '${h}h';
  return '${h}h ${m}m';
}

/// Opens the bottom sheet shown when the user stops the timer, to save it as a single
/// timesheet entry or split it into two entries across different tasks.
Future<void> showTimerStopDialog(
  BuildContext context,
  TimesheetProvider provider,
) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    enableDrag: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TimerStopSheet(provider: provider),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// Main sheet
// ─────────────────────────────────────────────────────────────────────────────

/// Stop-timer bottom sheet with Single Entry and Split Entry modes.
class _TimerStopSheet extends StatefulWidget {
  final TimesheetProvider provider;
  const _TimerStopSheet({required this.provider});

  @override
  State<_TimerStopSheet> createState() => _TimerStopSheetState();
}

/// State for [_TimerStopSheet]; holds the single-entry and split-entry form values and performs the save.
class _TimerStopSheetState extends State<_TimerStopSheet> {
  bool _splitMode = false;
  bool _goingRight = true;
  bool _isSaving = false;

  // ── Single-entry ──────────────────────────────────────────────────────────
  late int? _sProjectId;
  late int? _sTaskId;
  late String? _sProjectName;
  late String? _sTaskName;
  final _sDescCtrl = TextEditingController();

  // ── Split: fraction (0.05–0.95) drives the time split ────────────────────
  double _splitFraction = 0.5;

  // ── Split task-1 ──────────────────────────────────────────────────────────
  late int? _t1ProjectId;
  late int? _t1TaskId;
  late String? _t1ProjectName;
  late String? _t1TaskName;
  final _t1DescCtrl = TextEditingController();

  // ── Split task-2 ──────────────────────────────────────────────────────────
  int? _t2ProjectId;
  int? _t2TaskId;
  String? _t2ProjectName;
  String? _t2TaskName;
  final _t2DescCtrl = TextEditingController();

  // ── Derived ───────────────────────────────────────────────────────────────
  Duration get _total => widget.provider.currentDuration;

  Duration get _t1Dur =>
      Duration(seconds: (_total.inSeconds * _splitFraction).round());

  Duration get _t2Dur {
    final r = _total - _t1Dur;
    return r.isNegative ? Duration.zero : r;
  }

  // A single entry shorter than 1 minute is still saveable: it is logged as
  // the 1-minute minimum (see _minDurationWarning / _onSave). A split needs
  // at least 1 minute in each part.
  bool get _canSaveSingle =>
      _total.inSeconds >= 1 &&
      _sProjectId != null && _sDescCtrl.text.trim().isNotEmpty;

  bool get _canSaveSplit =>
      _t1Dur.inSeconds >= 60 &&
      _t2Dur.inSeconds >= 60 &&
      _t1ProjectId != null &&
      _t1DescCtrl.text.trim().isNotEmpty &&
      _t2ProjectId != null &&
      _t2DescCtrl.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    final p = widget.provider;
    _sProjectId = p.activeProjectId;
    _sTaskId = p.activeTaskId;
    _sProjectName = p.activeProjectName;
    _sTaskName = p.activeTaskName;

    _t1ProjectId = p.activeProjectId;
    _t1TaskId = p.activeTaskId;
    _t1ProjectName = p.activeProjectName;
    _t1TaskName = p.activeTaskName;
  }

  @override
  void dispose() {
    _sDescCtrl.dispose();
    _t1DescCtrl.dispose();
    _t2DescCtrl.dispose();
    super.dispose();
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.92),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _handle(isDark),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(isDark),
                  const SizedBox(height: 14),
                  _timerSummary(isDark),
                  const SizedBox(height: 18),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _modeToggle(isDark),
                    const SizedBox(height: 20),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOutCubic,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, animation) {
                          final isIncoming =
                              child.key == ValueKey(_splitMode ? 'split' : 'single');
                          final slideIn = isIncoming ? (_goingRight ? 0.18 : -0.18) : 0.0;
                          final slideOut = isIncoming ? 0.0 : (_goingRight ? -0.18 : 0.18);
                          return FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: Offset(isIncoming ? slideIn : slideOut, 0),
                                end: Offset.zero,
                              ).animate(CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutCubic,
                              )),
                              child: child,
                            ),
                          );
                        },
                        child: _splitMode
                            ? KeyedSubtree(
                                key: const ValueKey('split'),
                                child: _splitForm(isDark),
                              )
                            : KeyedSubtree(
                                key: const ValueKey('single'),
                                child: ValueListenableBuilder(
                                  valueListenable: _sDescCtrl,
                                  builder: (_, __, ___) => _singleForm(isDark),
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            _bottomBar(isDark),
          ],
        ),
      ),
    );
  }

  Widget _handle(bool isDark) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? Colors.grey[700] : Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      );

  Widget _header(bool isDark) => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Text('Stop Timer',
                style: GoogleFonts.manrope(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black)),
          ),
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : Colors.black.withValues(alpha: 0.06),
              ),
              child: Icon(
                Icons.close_rounded,
                size: 18,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ),
        ],
      );

  Widget _timerSummary(bool isDark) {
    final p = widget.provider;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : _kRed.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.08)
                : _kRed.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.activeTaskName ?? p.activeProjectName ?? 'Running Timer',
                  style: GoogleFonts.manrope(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87),
                  overflow: TextOverflow.ellipsis,
                ),
                if (p.activeTaskName != null && p.activeProjectName != null)
                  Text(p.activeProjectName!,
                      style: GoogleFonts.manrope(
                          fontSize: 12,
                          color: isDark
                              ? Colors.grey[500]
                              : Colors.grey[500])),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(_fmt(_total),
              style: GoogleFonts.manrope(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: _kRed,
                  letterSpacing: 0.5)),
        ],
      ),
    );
  }

  Widget _modeToggle(bool isDark) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey[900] : Colors.grey[100],
          borderRadius: BorderRadius.circular(12),
        ),
        child: LayoutBuilder(
          builder: (ctx, constraints) {
            final pillW = (constraints.maxWidth - 8) / 2;
            return SizedBox(
              height: 40,
              child: Stack(
                children: [
                  // Sliding pill
                  AnimatedAlign(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeInOutCubic,
                    alignment: _splitMode
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Container(
                      width: pillW,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _kRed,
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ),
                  // Tab labels on top of the pill
                  Row(
                    children: [
                      _ModeTab(
                        label: 'Single Entry',
                        icon: Icons.timer_outlined,
                        selected: !_splitMode,
                        isDark: isDark,
                        onTap: () => setState(() {
                          _goingRight = false;
                          _splitMode = false;
                        }),
                      ),
                      _ModeTab(
                        label: 'Split Entry',
                        icon: Icons.call_split_rounded,
                        selected: _splitMode,
                        isDark: isDark,
                        onTap: () => setState(() {
                          _goingRight = true;
                          _splitMode = true;
                        }),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      );

  // ── Single form ───────────────────────────────────────────────────────────

  Widget _singleForm(bool isDark) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Label('Log to', isDark: isDark),
          const SizedBox(height: 10),
          _PickerTile(
            icon: Icons.folder_outlined,
            label: 'Project',
            value: _sProjectName,
            isDark: isDark,
            accent: isDark ? Colors.white : Colors.black,
            isRequired: true,
            onTap: () => _pickProjectTask(
              onSelected: (pId, pName, tId, tName) => setState(() {
                _sProjectId = pId;
                _sProjectName = pName;
                _sTaskId = tId;
                _sTaskName = tName;
              }),
            ),
          ),
          const SizedBox(height: 8),
          _PickerTile(
            icon: Icons.task_alt_outlined,
            label: 'Task',
            value: _sTaskName ?? 'No specific task',
            isDark: isDark,
            accent: isDark ? Colors.white : Colors.black,
            onTap: _sProjectId == null
                ? null
                : () => _pickProjectTask(
                      initialProjectId: _sProjectId,
                      initialProjectName: _sProjectName,
                      onSelected: (pId, pName, tId, tName) => setState(() {
                        _sProjectId = pId;
                        _sProjectName = pName;
                        _sTaskId = tId;
                        _sTaskName = tName;
                      }),
                    ),
          ),
          const SizedBox(height: 16),
          _Label('Description', isDark: isDark, isRequired: true),
          const SizedBox(height: 8),
          _DescField(controller: _sDescCtrl, isDark: isDark, isRequired: true),
        ],
      );

  // ── Split form ────────────────────────────────────────────────────────────

  Widget _splitForm(bool isDark) {
    return ValueListenableBuilder(
      valueListenable: _t1DescCtrl,
      builder: (_, __, ___) => ValueListenableBuilder(
        valueListenable: _t2DescCtrl,
        builder: (_, __, ___) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _splitAllocator(isDark),
            const SizedBox(height: 22),
            _taskSection(
              index: 1,
              isDark: isDark,
              accent: isDark ? Colors.white : Colors.black,
              duration: _t1Dur,
              projectName: _t1ProjectName,
              taskName: _t1TaskName,
              descCtrl: _t1DescCtrl,
              onPick: () => _pickProjectTask(
                onSelected: (pId, pName, tId, tName) => setState(() {
                  _t1ProjectId = pId;
                  _t1ProjectName = pName;
                  _t1TaskId = tId;
                  _t1TaskName = tName;
                }),
              ),
              onPickTask: _t1ProjectId == null
                  ? null
                  : () => _pickProjectTask(
                        initialProjectId: _t1ProjectId,
                        initialProjectName: _t1ProjectName,
                        onSelected: (pId, pName, tId, tName) => setState(() {
                          _t1ProjectId = pId;
                          _t1ProjectName = pName;
                          _t1TaskId = tId;
                          _t1TaskName = tName;
                        }),
                      ),
            ),
            const SizedBox(height: 20),
            Divider(
              color: isDark ? Colors.grey[800] : Colors.grey[200],
              height: 1,
            ),
            const SizedBox(height: 20),
            _taskSection(
              index: 2,
              isDark: isDark,
              accent: isDark ? Colors.white : Colors.black,
              duration: _t2Dur,
              projectName: _t2ProjectName,
              taskName: _t2TaskName,
              descCtrl: _t2DescCtrl,
              onPick: () => _pickProjectTask(
                onSelected: (pId, pName, tId, tName) => setState(() {
                  _t2ProjectId = pId;
                  _t2ProjectName = pName;
                  _t2TaskId = tId;
                  _t2TaskName = tName;
                }),
              ),
              onPickTask: _t2ProjectId == null
                  ? null
                  : () => _pickProjectTask(
                        initialProjectId: _t2ProjectId,
                        initialProjectName: _t2ProjectName,
                        onSelected: (pId, pName, tId, tName) => setState(() {
                          _t2ProjectId = pId;
                          _t2ProjectName = pName;
                          _t2TaskId = tId;
                          _t2TaskName = tName;
                        }),
                      ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Time split slider ─────────────────────────────────────────────────────

  Widget _splitAllocator(bool isDark) {
    final labelColor = isDark ? Colors.white70 : Colors.black;
    final t2LabelColor = isDark ? Colors.white70 : Colors.black;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      decoration: BoxDecoration(
        color: isDark ? Colors.grey[900] : const Color(0xFFF7F8FA),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Task 1 duration
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Task 1',
                      style: GoogleFonts.manrope(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: labelColor,
                          letterSpacing: 0.3)),
                  const SizedBox(height: 2),
                  Text(_shortDur(_t1Dur),
                      style: GoogleFonts.manrope(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : Colors.black)),
                ],
              ),
              const Spacer(),
              // Task 2 duration
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('Task 2',
                      style: GoogleFonts.manrope(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: t2LabelColor,
                          letterSpacing: 0.3)),
                  const SizedBox(height: 2),
                  Text(_shortDur(_t2Dur),
                      style: GoogleFonts.manrope(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : Colors.black)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 6,
              activeTrackColor: _kRed,
              inactiveTrackColor:
                  isDark ? const Color(0xFF424242) : Colors.grey[300],
              thumbColor: Colors.white,
              thumbShape:
                  const RoundSliderThumbShape(enabledThumbRadius: 11),
              overlayColor: _kRed.withValues(alpha: 0.12),
              overlayShape:
                  const RoundSliderOverlayShape(overlayRadius: 20),
            ),
            child: Slider(
              value: _splitFraction,
              min: 0.05,
              max: 0.95,
              onChanged: (v) => setState(() => _splitFraction = v),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Text(
                  '${(_splitFraction * 100).round()}%',
                  style: GoogleFonts.manrope(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: labelColor),
                ),
                const Spacer(),
                Text(
                  '${(100 - (_splitFraction * 100).round())}%',
                  style: GoogleFonts.manrope(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: t2LabelColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Task entry section ────────────────────────────────────────────────────

  Widget _taskSection({
    required int index,
    required bool isDark,
    required Color accent,
    required Duration duration,
    required String? projectName,
    required String? taskName,
    required TextEditingController descCtrl,
    required VoidCallback onPick,
    required VoidCallback? onPickTask,
  }) {
    final badgeTextColor =
        accent.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section header
        Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration:
                  BoxDecoration(color: accent, shape: BoxShape.circle),
              child: Center(
                child: Text('$index',
                    style: TextStyle(
                        color: badgeTextColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(width: 8),
            Text('Task $index',
                style: GoogleFonts.manrope(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(width: 8),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: isDark ? 0.15 : 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(_shortDur(duration),
                  style: GoogleFonts.manrope(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: accent)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _PickerTile(
          icon: Icons.folder_outlined,
          label: 'Project',
          value: projectName,
          isDark: isDark,
          accent: accent,
          isRequired: true,
          onTap: onPick,
        ),
        const SizedBox(height: 8),
        _PickerTile(
          icon: Icons.task_alt_outlined,
          label: 'Task',
          value: taskName ?? 'No specific task',
          isDark: isDark,
          accent: accent,
          onTap: onPickTask,
        ),
        const SizedBox(height: 10),
        _Label('Description', isDark: isDark, isRequired: true),
        const SizedBox(height: 8),
        _DescField(controller: descCtrl, isDark: isDark, compact: true, isRequired: true),
      ],
    );
  }

  // ── Bottom action bar ─────────────────────────────────────────────────────

  Widget _bottomBar(bool isDark) {
    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 14,
        bottom: 14 + MediaQuery.of(context).padding.bottom,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        border: Border(
            top: BorderSide(
                color: isDark ? Colors.grey[800]! : Colors.grey[200]!)),
      ),
      child: ValueListenableBuilder(
        valueListenable: _sDescCtrl,
        builder: (_, __, ___) => ValueListenableBuilder(
          valueListenable: _t1DescCtrl,
          builder: (_, __, ___) => ValueListenableBuilder(
            valueListenable: _t2DescCtrl,
            builder: (_, __, ___) {
              final canSave =
                  _splitMode ? _canSaveSplit : _canSaveSingle;
              final warning = _minDurationWarning();
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (warning != null) ...[
                    _buildWarning(warning, isDark),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: MoboButton.secondary(
                          label: 'Cancel',
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: MoboButton.primary(
                          label: _isSaving
                              ? 'Saving…'
                              : (!_splitMode && _total.inSeconds < 60
                                  ? 'Save as 1 min'
                                  : 'Save Timesheet'),
                          // Spinner + "Saving…" while the save is in flight.
                          isLoading: _isSaving,
                          onPressed:
                              (canSave && !_isSaving) ? _onSave : null,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Explains the 1-minute minimum: for a single entry it says the short
  /// timer will be saved as 1 minute; for a split it says why Save is
  /// disabled. Null when the duration is long enough.
  String? _minDurationWarning() {
    if (!_splitMode) {
      if (_total.inSeconds >= 60) return null;
      return 'This timer has only run ${_total.inSeconds}s. Timesheet entries '
          'are at least 1 minute, so it will be saved as 1 minute.';
    }
    final shortParts = <String>[
      if (_t1Dur.inSeconds < 60) 'Entry 1',
      if (_t2Dur.inSeconds < 60) 'Entry 2',
    ];
    if (shortParts.isEmpty) return null;
    return '${shortParts.join(' and ')} must be at least 1 minute. '
        'Adjust the split or let the timer run longer.';
  }

  Widget _buildWarning(String message, bool isDark) {
    const color = Color(0xFFF5A623);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.14 : 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.manrope(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                height: 1.35,
                color: isDark ? Colors.orange[200] : const Color(0xFF8A5A00),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Save logic ────────────────────────────────────────────────────────────

  Future<void> _onSave() async {
    setState(() => _isSaving = true);
    final provider = widget.provider;
    final navigator = Navigator.of(context);

    await provider.stopTimer();

    bool success;
    if (_splitMode) {
      success = await provider.saveTimerAsSplit(
        project1Id: _t1ProjectId!,
        task1Id: _t1TaskId,
        project1Name: _t1ProjectName,
        task1Name: _t1TaskName,
        description1: _t1DescCtrl.text.trim(),
        hours1: _t1Dur.inSeconds / 3600.0,
        project2Id: _t2ProjectId!,
        task2Id: _t2TaskId,
        project2Name: _t2ProjectName,
        task2Name: _t2TaskName,
        description2: _t2DescCtrl.text.trim(),
        hours2: _t2Dur.inSeconds / 3600.0,
      );
    } else {
      success = await provider.saveTimerAsTimesheetWithOverride(
        projectIdOverride: _sProjectId!,
        taskIdOverride: _sTaskId,
        projectNameOverride: _sProjectName,
        taskNameOverride: _sTaskName,
        descriptionOverride: _sDescCtrl.text.trim(),
        roundUpToMinute: true,
      );
    }

    if (!mounted) return;
    setState(() => _isSaving = false);
    // Success / queued-offline / Odoo's error message, whatever happened.
    showTimesheetSaveFeedback(context, provider);
    if (success) {
      navigator.pop();
    } else {
      // Nothing was stored: put the timer back to running so no time is lost
      // and the user can fix the problem and retry.
      await provider.resumeTimer();
    }
  }

  // ── Project / task picker ─────────────────────────────────────────────────

  void _pickProjectTask({
    int? initialProjectId,
    String? initialProjectName,
    required Function(int pId, String pName, int? tId, String? tName)
        onSelected,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ProjectTaskPickerSheet(
        initialProjectId: initialProjectId,
        initialProjectName: initialProjectName,
        onSelected: onSelected,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Project → Task picker
// ─────────────────────────────────────────────────────────────────────────────

/// Two-step bottom sheet for picking a project and then one of its tasks; reports the choice via [onSelected].
class _ProjectTaskPickerSheet extends StatefulWidget {
  final int? initialProjectId;
  final String? initialProjectName;
  /// Called with the chosen project id/name and, if one was picked, the task id/name.
  final Function(int pId, String pName, int? tId, String? tName) onSelected;

  const _ProjectTaskPickerSheet({
    this.initialProjectId,
    this.initialProjectName,
    required this.onSelected,
  });

  @override
  State<_ProjectTaskPickerSheet> createState() =>
      _ProjectTaskPickerSheetState();
}

/// State for [_ProjectTaskPickerSheet]; loads and filters projects and tasks.
class _ProjectTaskPickerSheetState
    extends State<_ProjectTaskPickerSheet> {
  int? _projId;
  String? _projName;
  List<dynamic> _tasks = [];
  bool _loadingTasks = false;
  String _projSearch = '';
  String _taskSearch = '';
  final _searchCtrl = TextEditingController();

  bool get _onTaskStep => _projId != null;

  @override
  void initState() {
    super.initState();
    if (widget.initialProjectId != null) {
      _projId = widget.initialProjectId;
      _projName = widget.initialProjectName;
      _loadTasks(_projId!);
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTasks(int projectId) async {
    setState(() => _loadingTasks = true);
    try {
      final tasks =
          await context.read<TaskProvider>().fetchTasksForProject(projectId);
      if (mounted) setState(() => _tasks = tasks);
    } finally {
      if (mounted) setState(() => _loadingTasks = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final projects = context.read<ProjectProvider>().projects;

    final filteredProjects = _projSearch.isEmpty
        ? projects
        : projects
            .where((p) => p.displayName
                .toLowerCase()
                .contains(_projSearch.toLowerCase()))
            .toList();

    final filteredTasks = _taskSearch.isEmpty
        ? _tasks
        : _tasks
            .where((t) => (t.name as String)
                .toLowerCase()
                .contains(_taskSearch.toLowerCase()))
            .toList();

    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[700] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
            child: Row(
              children: [
                if (_onTaskStep)
                  GestureDetector(
                    onTap: () {
                      _searchCtrl.clear();
                      setState(() {
                        _projId = null;
                        _projName = null;
                        _tasks = [];
                        _taskSearch = '';
                        _projSearch = '';
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Icon(Icons.arrow_back_rounded,
                          size: 22,
                          color:
                              isDark ? Colors.white : Colors.black87),
                    ),
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _onTaskStep ? 'Select Task' : 'Select Project',
                        style: GoogleFonts.manrope(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color:
                                isDark ? Colors.white : Colors.black),
                      ),
                      if (_onTaskStep && _projName != null)
                        Text(_projName!,
                            style: GoogleFonts.manrope(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[500])),
                    ],
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.10)
                          : Colors.black.withValues(alpha: 0.06),
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: isDark ? Colors.white70 : Colors.black54,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() {
                if (_onTaskStep) {
                  _taskSearch = v;
                } else {
                  _projSearch = v;
                }
              }),
              style: GoogleFonts.manrope(
                  fontSize: 14,
                  color: isDark ? Colors.white : Colors.black87),
              decoration: InputDecoration(
                hintText:
                    _onTaskStep ? 'Search tasks…' : 'Search projects…',
                hintStyle: GoogleFonts.manrope(
                    fontSize: 14,
                    color: isDark
                        ? Colors.grey[500]
                        : Colors.grey[400]),
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF2A2A2A)
                    : const Color(0xFFF2F4F6),
                prefixIcon: Icon(Icons.search_rounded,
                    size: 20,
                    color: isDark
                        ? Colors.grey[400]
                        : Colors.grey[500]),
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 12),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none),
              ),
            ),
          ),
          Divider(
              height: 12,
              color:
                  isDark ? Colors.grey[800] : const Color(0xFFEEEEEE)),
          if (_loadingTasks)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                  child: CircularProgressIndicator(color: _kRed)),
            )
          else if (!_onTaskStep)
            Flexible(
              child: filteredProjects.isEmpty
                  ? _emptyState('No projects found', isDark)
                  : ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                          16,
                          4,
                          16,
                          MediaQuery.of(context).padding.bottom + 16),
                      itemCount: filteredProjects.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(height: 6),
                      itemBuilder: (ctx, i) {
                        final proj = filteredProjects[i];
                        return _PickerListTile(
                          icon: Icons.folder_outlined,
                          title: proj.displayName,
                          isDark: isDark,
                          onTap: () async {
                            _searchCtrl.clear();
                            setState(() {
                              _projId = proj.id;
                              _projName = proj.displayName;
                              _taskSearch = '';
                            });
                            await _loadTasks(proj.id);
                          },
                        );
                      },
                    ),
            )
          else
            Flexible(
              child: ListView.separated(
                padding: EdgeInsets.fromLTRB(
                    16,
                    4,
                    16,
                    MediaQuery.of(context).padding.bottom + 16),
                itemCount: filteredTasks.length + 1,
                separatorBuilder: (_, __) =>
                    const SizedBox(height: 6),
                itemBuilder: (ctx, i) {
                  if (i == 0) {
                    return _PickerListTile(
                      icon: Icons.work_outline,
                      title: 'Just the Project',
                      subtitle: 'Log time without a specific task',
                      isDark: isDark,
                      onTap: () {
                        widget.onSelected(
                            _projId!, _projName!, null, null);
                        Navigator.of(context).pop();
                      },
                    );
                  }
                  final task = filteredTasks[i - 1];
                  return _PickerListTile(
                    icon: Icons.task_alt_outlined,
                    title: task.name as String,
                    isDark: isDark,
                    onTap: () {
                      widget.onSelected(_projId!, _projName!,
                          task.id as int, task.name as String);
                      Navigator.of(context).pop();
                    },
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _emptyState(String msg, bool isDark) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
            child: Text(msg,
                style: GoogleFonts.manrope(
                    fontSize: 14, color: Colors.grey[500]))),
      );
}

// ─────────────────────────────────────────────────────────────────────────────
// Small reusable widgets
// ─────────────────────────────────────────────────────────────────────────────

/// Segment button used to switch between Single Entry and Split Entry.
class _ModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected
        ? Colors.white
        : (isDark ? Colors.grey[400]! : Colors.grey[600]!);
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 40,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: color),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeInOutCubic,
                builder: (_, c, __) => Icon(icon, size: 16, color: c),
              ),
              const SizedBox(width: 6),
              TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: color),
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeInOutCubic,
                builder: (_, c, __) => Text(
                  label,
                  style: GoogleFonts.manrope(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: c,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small field label, with a red asterisk when [isRequired].
class _Label extends StatelessWidget {
  final String text;
  final bool isDark;
  final bool isRequired;

  const _Label(this.text, {required this.isDark, this.isRequired = false});

  @override
  Widget build(BuildContext context) {
    final labelStyle = GoogleFonts.manrope(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.3,
      color: isDark ? Colors.grey[400] : Colors.grey[600],
    );
    if (!isRequired) return Text(text, style: labelStyle);
    return RichText(
      text: TextSpan(
        text: text,
        style: labelStyle,
        children: [
          TextSpan(
            text: ' *',
            style: GoogleFonts.manrope(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: _kMandatoryRed,
            ),
          ),
        ],
      ),
    );
  }
}

/// Tappable form field that shows the current project/task selection and opens a picker.
class _PickerTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? value;
  final bool isDark;
  final Color accent;
  final VoidCallback? onTap;
  final bool isRequired;

  const _PickerTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.isDark,
    required this.accent,
    required this.onTap,
    this.isRequired = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasValue = value != null && value!.isNotEmpty;
    final disabled = onTap == null;
    final showError = isRequired && !hasValue && !disabled;

    final borderColor = showError
        ? accent.withValues(alpha: 0.55)
        : isDark
            ? Colors.grey[800]!
            : (hasValue ? accent.withValues(alpha: 0.2) : Colors.grey[200]!);

    final bgColor = isDark
        ? Colors.white.withValues(alpha: 0.04)
        : showError
            ? accent.withValues(alpha: 0.04)
            : (hasValue
                ? accent.withValues(alpha: 0.04)
                : Colors.grey.withValues(alpha: 0.04));

    final iconColor = showError
        ? accent.withValues(alpha: 0.7)
        : hasValue
            ? accent
            : (isDark ? Colors.grey[500] : Colors.grey[400]);

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: disabled ? 0.5 : 1.0,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RichText(
                      text: TextSpan(
                        text: label,
                        style: GoogleFonts.manrope(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: showError
                              ? accent.withValues(alpha: 0.8)
                              : (isDark ? Colors.grey[500] : Colors.grey[500]),
                          letterSpacing: 0.3,
                        ),
                        children: isRequired
                            ? [
                                TextSpan(
                                  text: ' *',
                                  style: GoogleFonts.manrope(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: _kMandatoryRed,
                                  ),
                                )
                              ]
                            : [],
                      ),
                    ),
                    if (hasValue)
                      Text(value!,
                          style: GoogleFonts.manrope(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : Colors.black87),
                          overflow: TextOverflow.ellipsis)
                    else if (showError)
                      Text('Required',
                          style: GoogleFonts.manrope(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: accent.withValues(alpha: 0.6))),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded,
                  size: 18,
                  color: isDark ? Colors.grey[600] : Colors.grey[400]),
            ],
          ),
        ),
      ),
    );
  }
}

/// Multi-line description text field for a timesheet entry.
class _DescField extends StatelessWidget {
  final TextEditingController controller;
  final bool isDark;
  final bool compact;
  final bool isRequired;

  const _DescField({
    required this.controller,
    required this.isDark,
    this.compact = false,
    this.isRequired = false,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.20)
        : Colors.black.withValues(alpha: 0.20);

    return TextField(
      controller: controller,
      maxLines: compact ? 2 : 3,
      style: GoogleFonts.manrope(
          fontSize: 14, color: isDark ? Colors.white : Colors.black),
      decoration: InputDecoration(
        hintText: 'What did you work on?',
        hintStyle: GoogleFonts.manrope(
            fontSize: 13,
            color: isDark ? Colors.grey[600] : Colors.grey[400]),
        filled: true,
        fillColor: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF5F5F5),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor, width: 1)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(color: borderColor, width: 1)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
                color: Theme.of(context).primaryColor, width: 1.5)),
        contentPadding: const EdgeInsets.all(12),
      ),
    );
  }
}

/// List row used inside the project/task picker.
class _PickerListTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final bool isDark;
  final VoidCallback onTap;

  const _PickerListTile({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.grey.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon,
                size: 20,
                color: isDark ? Colors.grey[400] : Colors.grey[600]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: GoogleFonts.manrope(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : Colors.black87)),
                  if (subtitle != null)
                    Text(subtitle!,
                        style: GoogleFonts.manrope(
                            fontSize: 12,
                            color: isDark
                                ? Colors.grey[500]
                                : Colors.grey[500])),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded,
                size: 18,
                color: isDark ? Colors.grey[600] : Colors.grey[400]),
          ],
        ),
      ),
    );
  }
}
