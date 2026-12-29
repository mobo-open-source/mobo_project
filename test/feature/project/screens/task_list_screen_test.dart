import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/features/project/screens/task_list_screen.dart';
import 'package:mobo_project/features/project/provider/task_provider.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/features/company/providers/company_provider.dart';
import 'package:mobo_project/core/theme/theme_provider.dart';
import 'package:mobo_project/core/services/session_service.dart';
import 'package:mobo_project/features/project/model/task_model.dart';

@GenerateNiceMocks([
  MockSpec<TaskProvider>(),
  MockSpec<ProfileProvider>(),
  MockSpec<CompanyProvider>(),
  MockSpec<ThemeProvider>(),
  MockSpec<TimesheetProvider>(),
])
import 'task_list_screen_test.mocks.dart';
import 'package:mobo_project/features/timesheet/provider/timesheet_provider.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  late MockTaskProvider mockTaskProvider;
  late MockProfileProvider mockProfileProvider;
  late MockCompanyProvider mockCompanyProvider;
  late MockThemeProvider mockThemeProvider;
  late MockTimesheetProvider mockTimesheetProvider;

  setUp(() {
    mockTaskProvider = MockTaskProvider();
    mockProfileProvider = MockProfileProvider();
    mockCompanyProvider = MockCompanyProvider();
    mockThemeProvider = MockThemeProvider();
    mockTimesheetProvider = MockTimesheetProvider();

    // Setup default responses
    when(mockTaskProvider.tasks).thenReturn([]);
    when(mockTaskProvider.isLoading).thenReturn(false);
    when(mockTaskProvider.totalCount).thenReturn(0);
    when(mockTaskProvider.currentPage).thenReturn(0);
    when(mockTaskProvider.itemsPerPage).thenReturn(40);
    when(mockTaskProvider.selectedFilters).thenReturn({});
    when(mockTaskProvider.selectedGroupBy).thenReturn(null);
    // The screen only renders the list once the loaded tasks belong to the
    // current tab ('My Tasks' by default).
    when(mockTaskProvider.tasksForFilter).thenReturn('my_tasks');

    when(mockProfileProvider.userAvatar).thenReturn(null);
    when(mockProfileProvider.isProjectManager).thenReturn(false);
    when(mockProfileProvider.fetchUserProfile()).thenAnswer((_) async {});

    when(mockCompanyProvider.companies).thenReturn([]);
    when(mockCompanyProvider.isLoading).thenReturn(false);
    
    when(mockThemeProvider.themeMode).thenReturn(ThemeMode.light);

    when(mockTimesheetProvider.isTimerRunning).thenReturn(false);
    when(mockTimesheetProvider.activeTaskId).thenReturn(null);

    when(mockTaskProvider.fetchAllTasks(
      forceRefresh: anyNamed('forceRefresh'),
      quickFilter: anyNamed('quickFilter'),
      filters: anyNamed('filters'),
      groupBy: anyNamed('groupBy'),
    )).thenAnswer((_) async {});
    
    when(mockTaskProvider.loadUserNames()).thenAnswer((_) async {});
  });

  Widget createWidgetUnderTest() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TaskProvider>.value(value: mockTaskProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: mockProfileProvider),
        ChangeNotifierProvider<CompanyProvider>.value(value: mockCompanyProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: mockThemeProvider),
        ChangeNotifierProvider<TimesheetProvider>.value(value: mockTimesheetProvider),
        ChangeNotifierProvider<SessionService>.value(value: SessionService()),
      ],
      child: const MaterialApp(
        home: TaskListScreen(),
      ),
    );
  }

  testWidgets('TaskListScreen shows title and search bar', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2000, 3000));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Tasks'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('TaskListScreen shows tasks when available', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2000, 3000));
    final task = TaskModel(
      id: 1,
      name: 'Test Task',
      projectId: 1,
      projectName: 'Test Project',
      stageId: 1,
      stageName: 'New',
    );
    when(mockTaskProvider.tasks).thenReturn([task]);
    when(mockTaskProvider.totalCount).thenReturn(1);

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Test Task'), findsOneWidget);
  });

  testWidgets('TaskListScreen renders without crashing when loading', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2000, 3000));
    when(mockTaskProvider.isLoading).thenReturn(true);

    await tester.pumpWidget(createWidgetUnderTest());
    // Also lets the delayed background prefetch (800ms) run.
    await tester.pump(const Duration(seconds: 1));

    // Verify the widget tree exists and renders the screen
    expect(find.byType(TaskListScreen), findsOneWidget);
  });

  testWidgets('TaskListScreen shows empty state when no tasks', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2000, 3000));
    when(mockTaskProvider.tasks).thenReturn([]);
    when(mockTaskProvider.totalCount).thenReturn(0);

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump(const Duration(seconds: 1));

    // Verify no task items are present
    expect(find.byType(ListTile), findsNothing);
  });
}
