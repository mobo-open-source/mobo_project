import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:mobo_project/feature/timesheet/screens/timesheet_entry_screen.dart';
import 'package:mobo_project/feature/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/feature/project/provider/project_provider.dart';
import 'package:mobo_project/feature/project/provider/task_provider.dart';
import 'package:mobo_project/feature/project/model/project_model.dart';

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

  Widget createWidgetUnderTest() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TimesheetProvider>.value(value: mockTimesheetProvider),
        ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
        ChangeNotifierProvider<TaskProvider>.value(value: mockTaskProvider),
      ],
      child: const MaterialApp(
        home: TimesheetEntryScreen(),
      ),
    );
  }

  testWidgets('TimesheetEntryScreen renders all form fields', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('Add Timesheet'), findsOneWidget);
    expect(find.text('Select Project'), findsOneWidget);
    expect(find.text('Select Task'), findsOneWidget);
    expect(find.text('Hours'), findsOneWidget);
    expect(find.text('What did you work on?'), findsOneWidget);
    expect(find.text('LOG TIME'), findsOneWidget);
  });

  testWidgets('Selecting a project triggers task loading', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    final projects = [
      ProjectModel(id: 1, name: 'Project A', displayName: 'Project A'),
    ];
    when(mockProjectProvider.projects).thenReturn(projects);

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    // Open dropdown - find the one below the label
    await tester.tap(find.byType(DropdownButton2<int>).first);
    await tester.pumpAndSettle();

    // Select project - the last one is the one in the menu
    await tester.tap(find.text('Project A').last);
    await tester.pumpAndSettle();

    verify(mockTaskProvider.fetchTasksForLookup(1)).called(1);
  });

  testWidgets('Validation shows error when required fields are missing', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    final button = find.text('LOG TIME');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    // SnackBar should appear if project is missing
    expect(find.text('Please fill all required fields'), findsOneWidget);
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

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    // Select project
    await tester.tap(find.byType(DropdownButton2<int>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Project A').last);
    await tester.pumpAndSettle();

    // Enter hours
    await tester.enterText(find.byType(TextFormField).first, '2.5');
    
    // Enter description
    await tester.enterText(find.byType(TextFormField).last, 'Testing work');

    final button = find.text('LOG TIME');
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
  });
}
