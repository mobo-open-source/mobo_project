import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/features/timesheet/screens/quick_log_screen.dart';
import 'package:mobo_project/features/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/features/project/provider/project_provider.dart';
import 'package:mobo_project/features/project/provider/task_provider.dart';
import 'package:mobo_project/features/project/model/project_model.dart';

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

  Widget createWidgetUnderTest({Widget home = const QuickLogScreen()}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TimesheetProvider>.value(value: mockTimesheetProvider),
        ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
        ChangeNotifierProvider<TaskProvider>.value(value: mockTaskProvider),
      ],
      child: MaterialApp(home: home),
    );
  }

  testWidgets('QuickLogScreen renders and shows title', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('Quick Log'), findsOneWidget);
    expect(find.text('Duration'), findsOneWidget);
    expect(find.text('Project Details'), findsOneWidget);
    expect(find.text('LOG TIME'), findsOneWidget);
  });

  testWidgets('Preset buttons update hours input', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    // Default is 1.0 hours (from controller init), shown formatted.
    expect(find.text('1h'), findsOneWidget);

    // Tap 2.0h preset
    await tester.tap(find.text('2.0h'));
    await tester.pumpAndSettle();

    expect(find.text('2h'), findsOneWidget);
  });

  testWidgets('LOG TIME stays disabled when no project selected', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    final logButton = find.ancestor(
      of: find.text('LOG TIME'),
      matching: find.byType(ElevatedButton),
    );
    expect(tester.widget<ElevatedButton>(logButton).onPressed, isNull);

    await tester.tap(find.text('LOG TIME'));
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
      ),
    );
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
    when(
      mockTimesheetProvider.lastSaveResult,
    ).thenReturn(const TimesheetSaveResult(TimesheetSaveStatus.saved));

    // Open the screen from another route so its closing pop can be checked.
    await tester.pumpWidget(createWidgetUnderTest(home: const _Launcher()));
    await tester.tap(find.text('Open'));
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
    expect(find.byType(QuickLogScreen), findsNothing);
  });
}

/// Home route that opens [QuickLogScreen] on top of itself.
class _Launcher extends StatelessWidget {
  const _Launcher();

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const QuickLogScreen()),
      ),
      child: const Text('Open'),
    );
  }
}
