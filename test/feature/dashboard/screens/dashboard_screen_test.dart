import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/feature/dashboard/screens/dashboard_screen.dart';
import 'package:mobo_project/feature/project/model/project_model.dart';
import 'package:mobo_project/feature/project/provider/project_provider.dart';
import 'package:mobo_project/feature/project/provider/task_provider.dart';
import 'package:mobo_project/feature/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/base_app/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/core/providers/main_navigation_provider.dart';
import 'package:mobo_project/base_app/features/company/providers/company_provider.dart';
import 'package:mobo_project/base_app/core/services/session_service.dart';

@GenerateNiceMocks([
  MockSpec<ProjectProvider>(),
  MockSpec<TaskProvider>(),
  MockSpec<TimesheetProvider>(),
  MockSpec<ProfileProvider>(),
  MockSpec<MainNavigationProvider>(),
  MockSpec<CompanyProvider>(),
])
import 'dashboard_screen_test.mocks.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  late MockProjectProvider mockProjectProvider;
  late MockTaskProvider mockTaskProvider;
  late MockTimesheetProvider mockTimesheetProvider;
  late MockProfileProvider mockProfileProvider;
  late MockMainNavigationProvider mockMainNavigationProvider;
  late MockCompanyProvider mockCompanyProvider;

  setUp(() {
    mockProjectProvider = MockProjectProvider();
    mockTaskProvider = MockTaskProvider();
    mockTimesheetProvider = MockTimesheetProvider();
    mockProfileProvider = MockProfileProvider();
    mockMainNavigationProvider = MockMainNavigationProvider();
    mockCompanyProvider = MockCompanyProvider();

    // Default stubs
    when(mockCompanyProvider.companies).thenReturn([]);
    when(mockCompanyProvider.selectedCompanyId).thenReturn(null);
    when(mockCompanyProvider.isLoading).thenReturn(false);
    when(mockProjectProvider.projects).thenReturn([]);
    when(mockProjectProvider.isLoading).thenReturn(false);
    
    when(mockTaskProvider.tasks).thenReturn([]);
    when(mockTaskProvider.isLoading).thenReturn(false);

    when(mockTimesheetProvider.timesheets).thenReturn([]);
    when(mockTimesheetProvider.isLoading).thenReturn(false);
    when(mockTimesheetProvider.todayHours).thenReturn(0.0);
    when(mockTimesheetProvider.weeklyHours).thenReturn(0.0);
    when(mockTimesheetProvider.isTimerRunning).thenReturn(false);
    when(mockTimesheetProvider.currentDuration).thenReturn(Duration.zero);
    when(mockTimesheetProvider.getFavoriteProjectAndTask()).thenReturn(null);

    when(mockProfileProvider.userData).thenReturn({'name': 'Test User'});
    when(mockProfileProvider.userAvatar).thenReturn(null);

    // Mock initial data fetch methods
    when(mockTaskProvider.fetchAllTasks(
      quickFilter: anyNamed('quickFilter'),
      forceRefresh: anyNamed('forceRefresh'),
    )).thenAnswer((_) async {});
    
    when(mockTimesheetProvider.fetchTimesheets(
      forceRefresh: anyNamed('forceRefresh'),
    )).thenAnswer((_) async {});

    when(mockProjectProvider.fetchProjects(
      forceRefresh: anyNamed('forceRefresh'),
    )).thenAnswer((_) async {});

    when(mockProfileProvider.fetchUserProfile(
      forceRefresh: anyNamed('forceRefresh'),
    )).thenAnswer((_) async {});
  });

  Widget createWidgetUnderTest() {
    return MaterialApp(
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
          ChangeNotifierProvider<TaskProvider>.value(value: mockTaskProvider),
          ChangeNotifierProvider<TimesheetProvider>.value(value: mockTimesheetProvider),
          ChangeNotifierProvider<ProfileProvider>.value(value: mockProfileProvider),
          ChangeNotifierProvider<MainNavigationProvider>.value(value: mockMainNavigationProvider),
          ChangeNotifierProvider<CompanyProvider>.value(value: mockCompanyProvider),
          ChangeNotifierProvider<SessionService>.value(value: SessionService()),
        ],
        child: const DashboardScreen(),
      ),
    );
  }

  testWidgets('DashboardScreen renders basic components', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2000, 3000));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump(); // Allow initState callbacks
    await tester.pump(const Duration(seconds: 4)); // Clear the 3s ReviewService delay

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Project Overview'), findsOneWidget);
    expect(find.text('Hello, Test User!'), findsOneWidget);
  });

  testWidgets('DashboardScreen shows summary stats', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2000, 3000));
    
    when(mockProjectProvider.projects).thenReturn(List.generate(5, (index) => ProjectModel(
      id: index,
      name: 'Project $index',
      displayName: 'Project $index',
      isActive: true,
    )));
    // Since we are using filteredProjects and other logic, we might need real models or more stubs.
    
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump();
    await tester.pump(const Duration(seconds: 4)); // Clear the 3s ReviewService delay

    expect(find.text('Total Projects'), findsOneWidget);
    expect(find.text('Open Tasks'), findsOneWidget);
  });

  testWidgets('DashboardScreen interactive elements', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2000, 3000));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump(const Duration(seconds: 1)); // Replaced pumpAndSettle to avoid timeout from animations

    // Check for "See All" buttons if they exist
    if (find.text('See All').evaluate().isNotEmpty) {
      await tester.tap(find.text('See All').first);
      await tester.pump(const Duration(seconds: 1));
    }
    
    // Clear the 3s ReviewService delay timer to prevent "Timer still pending" error
    await tester.pump(const Duration(seconds: 4));
    
    expect(find.byType(DashboardScreen), findsOneWidget);
  });
}

// Use real models for simplicity
