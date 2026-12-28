import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/widgets/mobo_button.dart';
import 'package:mobo_project/features/timesheet/screens/timesheet_entry_screen.dart';
import 'package:mobo_project/features/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/features/project/provider/project_provider.dart';
import 'package:mobo_project/features/project/provider/task_provider.dart';
import 'package:mobo_project/features/project/model/project_model.dart';

@GenerateNiceMocks([
  MockSpec<TimesheetProvider>(),
  MockSpec<ProjectProvider>(),
  MockSpec<TaskProvider>(),
])
import 'timesheet_entry_screen_test.mocks.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  late MockTimesheetProvider mockTimesheetProvider;
  late MockProjectProvider mockProjectProvider;
  late MockTaskProvider mockTaskProvider;

  setUp(() {
    mockTimesheetProvider = MockTimesheetProvider();
    mockProjectProvider = MockProjectProvider();
    mockTaskProvider = MockTaskProvider();

    when(mockProjectProvider.projects).thenReturn([]);
    when(mockProjectProvider.fetchProjects(forceRefresh: anyNamed('forceRefresh')))
        .thenAnswer((_) async {});
    
    when(mockTaskProvider.fetchTasksForLookup(any))
        .thenAnswer((_) async => []);
  });

  // dropdown_search puts each option's content under an IgnorePointer inside
  // its own InkWell, so taps go to that InkWell.
  Finder projectOption(String name) => find
      .ancestor(of: find.text(name).last, matching: find.byType(InkWell))
      .first;

  Widget createWidgetUnderTest({Widget home = const TimesheetEntryScreen()}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TimesheetProvider>.value(value: mockTimesheetProvider),
        ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
        ChangeNotifierProvider<TaskProvider>.value(value: mockTaskProvider),
      ],
      child: MaterialApp(home: home),
    );
  }

  testWidgets('TimesheetEntryScreen renders all form fields', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('Add Timesheet'), findsOneWidget);
    expect(find.text('Select project'), findsOneWidget);
    expect(find.text('Select task'), findsOneWidget);
    // Required fields: the label carries the red " *" marker.
    expect(find.text('Hours *'), findsOneWidget);
    expect(find.text('What did you work on? *'), findsOneWidget);
    expect(find.text('Log Time'), findsOneWidget);
  });

  testWidgets('Selecting a project triggers task loading', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    final projects = [
      ProjectModel(id: 1, name: 'Project A', displayName: 'Project A'),
    ];
    when(mockProjectProvider.projects).thenReturn(projects);

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    // Open the project dropdown
    await tester.tap(find.text('Select project'));
    await tester.pumpAndSettle();

    // Select project - the last one is the one in the menu
    await tester.tap(projectOption('Project A'));
    await tester.pumpAndSettle();

    verify(mockTaskProvider.fetchTasksForLookup(1)).called(1);
  });

  testWidgets('Log Time stays disabled while required fields are missing', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(
      tester.widget<MoboButton>(find.byType(MoboButton)).onPressed,
      isNull,
    );

    final button = find.text('Log Time');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    verifyNever(
      mockTimesheetProvider.quickLog(
        projectId: anyNamed('projectId'),
        taskId: anyNamed('taskId'),
        hours: anyNamed('hours'),
        description: anyNamed('description'),
        projectName: anyNamed('projectName'),
        taskName: anyNamed('taskName'),
        date: anyNamed('date'),
        status: anyNamed('status'),
      ),
    );
  });

  testWidgets('Successful log calls quickLog and pops screen', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    final projects = [
      ProjectModel(id: 1, name: 'Project A', displayName: 'Project A'),
    ];
    when(mockProjectProvider.projects).thenReturn(projects);
    when(mockTimesheetProvider.quickLog(
      projectId: anyNamed('projectId'),
      taskId: anyNamed('taskId'),
      hours: anyNamed('hours'),
      description: anyNamed('description'),
      projectName: anyNamed('projectName'),
      taskName: anyNamed('taskName'),
      date: anyNamed('date'),
    )).thenAnswer((_) async => true);
    when(
      mockTimesheetProvider.lastSaveResult,
    ).thenReturn(const TimesheetSaveResult(TimesheetSaveStatus.saved));

    // Open the screen from another route so its closing pop can be checked.
    await tester.pumpWidget(createWidgetUnderTest(home: const _Launcher()));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    // Select project
    await tester.tap(find.text('Select project'));
    await tester.pumpAndSettle();
    await tester.tap(projectOption('Project A'));
    await tester.pumpAndSettle();

    // Enter hours: the field opens the duration picker; type 2h 30m in its
    // Custom mode.
    await tester.tap(find.byType(TextFormField).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    final pickerFields = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextField),
    );
    await tester.enterText(pickerFields.at(0), '2');
    await tester.enterText(pickerFields.at(1), '30');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Enter description
    await tester.enterText(find.byType(TextFormField).last, 'Testing work');
    await tester.pump();

    final button = find.text('Log Time');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    verify(mockTimesheetProvider.quickLog(
      projectId: 1,
      hours: 2.5,
      description: 'Testing work',
      projectName: 'Project A',
      taskId: null,
      taskName: null,
      date: anyNamed('date'),
    )).called(1);
    expect(find.byType(TimesheetEntryScreen), findsNothing);
  });
}

/// Home route that opens [TimesheetEntryScreen] on top of itself.
class _Launcher extends StatelessWidget {
  const _Launcher();

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const TimesheetEntryScreen()),
      ),
      child: const Text('Open'),
    );
  }
}
