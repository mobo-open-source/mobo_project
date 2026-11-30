import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/feature/timesheet/screens/quick_log_screen.dart';
import 'package:mobo_project/feature/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/feature/project/provider/project_provider.dart';
import 'package:mobo_project/feature/project/provider/task_provider.dart';
import 'package:mobo_project/feature/project/model/project_model.dart';

@GenerateNiceMocks([
  MockSpec<TimesheetProvider>(),
  MockSpec<ProjectProvider>(),
  MockSpec<TaskProvider>(),
])
import 'quick_log_screen_test.mocks.dart';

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

    when(mockTimesheetProvider.getFavoriteProjectAndTask()).thenReturn(null);
  });

  Widget createWidgetUnderTest() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TimesheetProvider>.value(value: mockTimesheetProvider),
        ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
        ChangeNotifierProvider<TaskProvider>.value(value: mockTaskProvider),
      ],
      child: const MaterialApp(
        home: QuickLogScreen(),
      ),
    );
  }

  testWidgets('QuickLogScreen renders and shows title', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('Quick Log'), findsOneWidget);
    expect(find.text('DURATION'), findsOneWidget);
    expect(find.text('PROJECT'), findsOneWidget);
    expect(find.text('LOG TIME'), findsOneWidget);
  });

  testWidgets('Preset buttons update hours input', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    // Default is 1.0 (from controller init)
    expect(find.text('1.0'), findsOneWidget);

    // Tap 2.0h preset
    await tester.tap(find.text('2.0h'));
    await tester.pumpAndSettle();

    expect(find.text('2.0'), findsOneWidget);
  });

  testWidgets('Validation shows error when no project selected', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    await tester.tap(find.text('LOG TIME'));
    await tester.pumpAndSettle();

    expect(find.text('Please select a project'), findsOneWidget);
  });

  testWidgets('Successful quick log calls provider and pops', (WidgetTester tester) async {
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
    await tester.tap(find.text('Select Project'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Project A').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('LOG TIME'));
    await tester.pumpAndSettle();

    verify(mockTimesheetProvider.quickLog(
      projectId: 1,
      hours: 1.0,
      description: '',
      projectName: 'Project A',
      taskId: null,
      taskName: null,
      date: anyNamed('date'),
    )).called(1);
  });
}
