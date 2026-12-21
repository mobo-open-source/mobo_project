// Verification test: Group By subtitle text appears in PremiumFilterBottomSheet
// Run: flutter test test/group_by_subtitle_verify_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobo_project/core/widgets/premium_filter_bottom_sheet.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  // ── helpers ──────────────────────────────────────────────────────────────

  Widget wrap(Widget child) => MaterialApp(
        home: Scaffold(body: child),
      );

  Future<void> openSheet(
    WidgetTester tester,
    List<FilterGroup> groupByOptions, {
    String title = 'Filter & Group By',
  }) async {
    await tester.pumpWidget(wrap(
      Builder(builder: (ctx) {
        return ElevatedButton(
          onPressed: () => PremiumFilterBottomSheet.show(
            context: ctx,
            filterGroups: [],
            groupByOptions: groupByOptions,
            onApply: (_) {},
            title: title,
          ),
          child: const Text('Open'),
        );
      }),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    // Switch to Group By tab
    await tester.tap(find.text('Group By'));
    await tester.pumpAndSettle();
  }

  // ── Timesheet Group By ────────────────────────────────────────────────────

  testWidgets('Timesheet: Group By options all have subtitles', (tester) async {
    final subtitles = {
      'Project': 'Group entries by project',
      'Ancestor Task': 'Group by top-level parent task',
      'Task': 'Group entries by task',
      'Date': 'Group entries by date',
    };
    final options = subtitles.entries
        .map((e) => FilterOption(title: e.key, subtitle: e.value, value: false))
        .toList();
    final groupByOptions = [
      FilterGroup(title: 'Group By', options: options),
    ];

    await openSheet(tester, groupByOptions, title: 'Filter & Group By');

    // Verify "None" subtitle still present
    expect(find.text('Display as a simple list'), findsOneWidget,
        reason: '"None" subtitle must still appear');

    // Verify each option label and its subtitle
    for (final entry in subtitles.entries) {
      expect(find.text(entry.key), findsAtLeastNWidgets(1),
          reason: '${entry.key} option label missing');
      expect(find.text(entry.value), findsOneWidget,
          reason: 'subtitle for ${entry.key} missing');
    }
  });

  // ── Project Group By ──────────────────────────────────────────────────────

  testWidgets('Project: Group By options all have subtitles', (tester) async {
    final subtitles = {
      'Project Manager': 'Group by assigned project manager',
      'Status': 'Group by project status',
      'Tags': 'Group by project tags',
      'Company': 'Group by company',
      'Start Date': 'Group by project start date',
      'End Date': 'Group by project end date',
    };
    final options = subtitles.entries
        .map((e) => FilterOption(title: e.key, subtitle: e.value, value: false))
        .toList();
    final groupByOptions = [
      FilterGroup(title: 'Group By', options: options),
    ];

    await openSheet(tester, groupByOptions);

    expect(find.text('Display as a simple list'), findsOneWidget,
        reason: '"None" subtitle must still appear');

    for (final entry in subtitles.entries) {
      expect(find.text(entry.key), findsAtLeastNWidgets(1),
          reason: '${entry.key} option label missing');
      expect(find.text(entry.value), findsOneWidget,
          reason: 'subtitle for ${entry.key} missing');
    }
  });

  // ── Task Group By ─────────────────────────────────────────────────────────

  testWidgets('Task: Group By options all have subtitles', (tester) async {
    final subtitles = {
      'Assignees': 'Group by assigned team member',
      'Stage': 'Group by task stage',
      'Project': 'Group by associated project',
      'Milestone': 'Group by project milestone',
      'Tags': 'Group by task tags',
      'Customer': 'Group by customer name',
      'Company': 'Group by company',
      'Creation Date': 'Group by task creation date',
      'Assignment Date': 'Group by date assigned',
      'Last Stage Update': 'Group by last stage change date',
      'Deadline': 'Group by task deadline',
    };
    final options = subtitles.entries
        .map((e) => FilterOption(title: e.key, subtitle: e.value, value: false))
        .toList();
    final groupByOptions = [
      FilterGroup(title: 'Group By', options: options),
    ];

    await openSheet(tester, groupByOptions);

    expect(find.text('Display as a simple list'), findsOneWidget,
        reason: '"None" subtitle must still appear');

    for (final entry in subtitles.entries) {
      expect(find.text(entry.key), findsAtLeastNWidgets(1),
          reason: '${entry.key} option label missing');
      expect(find.text(entry.value), findsOneWidget,
          reason: 'subtitle for ${entry.key} missing');
    }
  });

  // ── Regression: selecting an option still marks it selected ──────────────

  testWidgets('Selecting a Group By option marks it selected (no regression)',
      (tester) async {
    bool applyCalled = false;
    Map<String, dynamic> appliedValues = {};

    final options = [
      FilterOption(title: 'Project', subtitle: 'Group entries by project', value: false),
      FilterOption(title: 'Task', subtitle: 'Group entries by task', value: false),
    ];
    final groupByOptions = [FilterGroup(title: 'Group By', options: options)];

    // Build a single widget that captures the apply callback
    await tester.pumpWidget(wrap(
      Builder(builder: (ctx) {
        return ElevatedButton(
          onPressed: () => PremiumFilterBottomSheet.show(
            context: ctx,
            filterGroups: [],
            groupByOptions: groupByOptions,
            onApply: (vals) {
              applyCalled = true;
              appliedValues = vals;
            },
          ),
          child: const Text('Open'),
        );
      }),
    ));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Switch to Group By tab if visible, otherwise content is already shown
    if (find.text('Group By').evaluate().isNotEmpty) {
      await tester.tap(find.text('Group By'));
      await tester.pumpAndSettle();
    }

    // Scroll Task option into view and select it
    await tester.ensureVisible(find.text('Task').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Task').last);
    await tester.pumpAndSettle();

    // Scroll Apply button into view and press it
    await tester.ensureVisible(find.text('Apply'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();

    expect(applyCalled, isTrue, reason: 'Apply callback must fire');
    final selectedKey = appliedValues.entries
        .where((e) => e.value == true)
        .map((e) => e.key)
        .toList();
    expect(selectedKey, isNotEmpty,
        reason: 'At least one group-by key should be true after selection');
  });
}
