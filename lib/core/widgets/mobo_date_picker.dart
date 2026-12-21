import 'package:flutter/material.dart';
import '../utils/color_constants.dart';

/// Themed wrapper around the Material date picker so every date picker in the
/// app uses the same Mobo colours (primary header, primary selection, primary
/// "today" border).
///
/// In portrait the dialog is [_CompactDatePickerDialog], which sizes the
/// calendar to the shown month's real week count; landscape keeps Flutter's own
/// side-by-side [DatePickerDialog].
class MoboDatePicker {
  /// Shows the themed date picker dialog. Dates are normalised to date-only; the range defaults to
  /// years 2000 to 2100 and the initial date to today. Resolves to the picked date, or null if cancelled.
  static Future<DateTime?> show({
    required BuildContext context,
    DateTime? initialDate,
    DateTime? firstDate,
    DateTime? lastDate,
    String? helpText,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final initial = DateUtils.dateOnly(initialDate ?? DateTime.now());
    final first = DateUtils.dateOnly(firstDate ?? DateTime(2000));
    final last = DateUtils.dateOnly(lastDate ?? DateTime(2100));

    return showDialog<DateTime>(
      context: context,
      builder: (context) => Theme(
        data: _theme(context, isDark),
        child: MediaQuery.orientationOf(context) == Orientation.landscape
            ? DatePickerDialog(
                initialDate: initial,
                firstDate: first,
                lastDate: last,
                helpText: helpText,
              )
            : _CompactDatePickerDialog(
                initialDate: initial,
                firstDate: first,
                lastDate: last,
                helpText: helpText,
              ),
      ),
    );
  }

  /// Derives the picker theme from the ambient one, applying the brand colours for the given brightness.
  static ThemeData _theme(BuildContext context, bool isDark) {
    final base = Theme.of(context);
    const primary = ColorConstants.primaryRed;
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        primary: primary,
        onPrimary: Colors.white,
        surface: isDark ? Colors.grey[850] : Colors.white,
        onSurface: isDark ? Colors.white : Colors.black,
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: isDark ? Colors.grey[850] : Colors.white,
        headerBackgroundColor: primary,
        headerForegroundColor: Colors.white,
        dayBackgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return primary;
          return Colors.transparent;
        }),
        dayForegroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return isDark ? Colors.white : Colors.black;
        }),
        todayBorder: const BorderSide(color: primary, width: 1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: primary),
      ),
    );
  }
}

/// Material 3 portrait date dialog (header, calendar or typed input, Cancel /
/// OK) whose calendar is cut to the shown month's week count. Flutter's own
/// dialog is a fixed 568px tall, which leaves an empty week row above the
/// buttons for any month that spans five weeks or fewer.
class _CompactDatePickerDialog extends StatefulWidget {
  const _CompactDatePickerDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    this.helpText,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final String? helpText;

  @override
  State<_CompactDatePickerDialog> createState() =>
      _CompactDatePickerDialogState();
}

class _CompactDatePickerDialogState extends State<_CompactDatePickerDialog> {
  // Mirrors CalendarDatePicker's portrait Material 3 layout: a 52px
  // month/arrows row above a grid of one weekday row plus up to six week rows.
  static const double _subHeaderHeight = 52;
  static const double _rowHeight = 48;
  static const int _maxWeekRows = 6;
  static const double _headerHeight = 120;
  static const double _dialogWidth = 360;

  final _formKey = GlobalKey<FormState>();
  late DateTime _selected = widget.initialDate;
  late DateTime _shownMonth = _monthOf(widget.initialDate);
  bool _inputMode = false;

  static DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);

  void _toggleMode() {
    setState(() {
      _inputMode = !_inputMode;
      _shownMonth = _monthOf(_selected);
    });
  }

  void _onDateChanged(DateTime date) => setState(() => _selected = date);

  void _cancel() => Navigator.pop(context);

  void _ok() {
    if (_inputMode) {
      final form = _formKey.currentState!;
      if (!form.validate()) return;
      form.save();
    }
    Navigator.pop(context, _selected);
  }

  /// Height of the calendar area once the unused week rows are cut off.
  double _calendarHeight(MaterialLocalizations localizations) {
    final weekRows = ((DateUtils.firstDayOffset(
                  _shownMonth.year,
                  _shownMonth.month,
                  localizations,
                ) +
                DateUtils.getDaysInMonth(_shownMonth.year, _shownMonth.month)) /
            DateTime.daysPerWeek)
        .ceil();
    // CalendarDatePicker stretches its grid with the text scale beyond 1.3.
    final textScale =
        MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 3).scale(14) /
            14;
    const fullGrid = _rowHeight * (_maxWeekRows + 1);
    final scaledGrid =
        textScale > 1.3 ? fullGrid + (_maxWeekRows + 1) * ((textScale - 1) * 8) : fullGrid;
    return _subHeaderHeight + scaledGrid * (weekRows + 1) / (_maxWeekRows + 1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final localizations = MaterialLocalizations.of(context);
    final pickerTheme = theme.datePickerTheme;

    return Dialog(
      backgroundColor: pickerTheme.backgroundColor,
      surfaceTintColor: Colors.transparent,
      shape: pickerTheme.shape,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SizedBox(
        width: _dialogWidth,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(theme, localizations),
              _inputMode
                  ? _buildInput()
                  : _buildCalendar(localizations),
              _buildActions(localizations),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, MaterialLocalizations localizations) {
    final foreground = theme.datePickerTheme.headerForegroundColor;
    return Container(
      height: _headerHeight,
      color: theme.datePickerTheme.headerBackgroundColor,
      padding: const EdgeInsetsDirectional.only(start: 24, end: 12, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          Text(
            widget.helpText ?? localizations.datePickerHelpText,
            style: theme.textTheme.labelMedium?.copyWith(color: foreground),
          ),
          const Spacer(),
          Row(
            children: [
              Expanded(
                child: Text(
                  localizations.formatMediumDate(_selected),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineLarge
                      ?.copyWith(color: foreground),
                ),
              ),
              IconButton(
                icon: Icon(
                  _inputMode ? Icons.calendar_today : Icons.edit_outlined,
                ),
                color: foreground,
                tooltip: _inputMode
                    ? localizations.calendarModeButtonLabel
                    : localizations.inputDateModeButtonLabel,
                onPressed: _toggleMode,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCalendar(MaterialLocalizations localizations) {
    return ClipRect(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        height: _calendarHeight(localizations),
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: CalendarDatePicker(
            initialDate: _selected,
            firstDate: widget.firstDate,
            lastDate: widget.lastDate,
            onDateChanged: _onDateChanged,
            onDisplayedMonthChanged: (month) =>
                setState(() => _shownMonth = _monthOf(month)),
          ),
        ),
      ),
    );
  }

  Widget _buildInput() {
    return Form(
      key: _formKey,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        child: SizedBox(
          height: 96,
          child: InputDatePickerFormField(
            initialDate: _selected,
            firstDate: widget.firstDate,
            lastDate: widget.lastDate,
            onDateSubmitted: _onDateChanged,
            onDateSaved: _onDateChanged,
            autofocus: true,
          ),
        ),
      ),
    );
  }

  Widget _buildActions(MaterialLocalizations localizations) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: _cancel,
            child: Text(localizations.cancelButtonLabel),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: _ok,
            child: Text(localizations.okButtonLabel),
          ),
        ],
      ),
    );
  }
}
