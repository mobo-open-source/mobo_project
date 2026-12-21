import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/features/timesheet/screens/timesheet_list_screen.dart';
import 'package:mobo_project/features/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/features/project/provider/project_provider.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/features/company/providers/company_provider.dart';
import 'package:mobo_project/core/theme/theme_provider.dart';
import 'package:mobo_project/features/project/provider/task_provider.dart';
import 'package:mobo_project/core/providers/main_navigation_provider.dart';
import 'package:mobo_project/core/services/session_service.dart';
import 'package:mobo_project/core/shared/widgets/global_timer_banner.dart';
import 'package:mobo_project/core/utils/global_keys.dart';

@GenerateNiceMocks([
  MockSpec<TimesheetProvider>(),
  MockSpec<ProjectProvider>(),
  MockSpec<ProfileProvider>(),
  MockSpec<CompanyProvider>(),
  MockSpec<ThemeProvider>(),
  MockSpec<MainNavigationProvider>(),
])
import 'timesheet_list_screen_test.mocks.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  late MockTimesheetProvider mockTimesheetProvider;
  late MockProjectProvider mockProjectProvider;
  late MockProfileProvider mockProfileProvider;
  late MockCompanyProvider mockCompanyProvider;
  late MockThemeProvider mockThemeProvider;

  setUp(() {
    mockTimesheetProvider = MockTimesheetProvider();
    mockProjectProvider = MockProjectProvider();
    mockProfileProvider = MockProfileProvider();
    mockCompanyProvider = MockCompanyProvider();
    mockThemeProvider = MockThemeProvider();

    // Setup default responses
    when(mockTimesheetProvider.timesheets).thenReturn([]);
    when(mockTimesheetProvider.allTimesheets).thenReturn([]);
    when(mockTimesheetProvider.isLoading).thenReturn(false);
    when(mockTimesheetProvider.isTimerRunning).thenReturn(false);
    when(mockTimesheetProvider.currentDuration).thenReturn(Duration.zero);
    when(mockTimesheetProvider.todayHours).thenReturn(0.0);
    when(mockTimesheetProvider.weeklyHours).thenReturn(0.0);
    when(mockTimesheetProvider.monthlyHours).thenReturn(0.0);
    when(mockTimesheetProvider.pendingCount).thenReturn(0);
    when(mockTimesheetProvider.isOfflineMode).thenReturn(false);
    when(mockTimesheetProvider.gpsEnabled).thenReturn(true);
    when(mockTimesheetProvider.currentPage).thenReturn(0);
    when(mockTimesheetProvider.itemsPerPage).thenReturn(40);
    when(mockTimesheetProvider.totalCount).thenReturn(0);
    when(mockTimesheetProvider.isPaused).thenReturn(false);
    when(mockTimesheetProvider.activeTaskName).thenReturn(null);
    when(mockTimesheetProvider.activeProjectId).thenReturn(null);

    when(mockCompanyProvider.companies).thenReturn([]);
    when(mockCompanyProvider.isLoading).thenReturn(false);
    when(mockThemeProvider.themeMode).thenReturn(ThemeMode.light);

    when(mockTimesheetProvider.initialize()).thenAnswer((_) async {});
    when(mockTimesheetProvider.fetchTimesheets(
      forceRefresh: anyNamed('forceRefresh'),
    )).thenAnswer((_) async {});

    when(mockProjectProvider.fetchProjects(
      forceRefresh: anyNamed('forceRefresh'),
    )).thenAnswer((_) async {});

    when(mockProfileProvider.userAvatar).thenReturn(null);
    when(mockProfileProvider.fetchUserProfile(
      forceRefresh: anyNamed('forceRefresh'),
    )).thenAnswer((_) async {});
  });

  Widget createWidgetUnderTest({bool withTimerBanner = false}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TimesheetProvider>.value(value: mockTimesheetProvider),
        ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: mockProfileProvider),
        ChangeNotifierProvider<CompanyProvider>.value(value: mockCompanyProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: mockThemeProvider),
        ChangeNotifierProvider<SessionService>.value(value: SessionService()),
      ],
      child: MaterialApp(
        // The running timer is shown by the app-wide chip that main.dart puts
        // around every screen.
        builder: withTimerBanner
            ? (context, child) => GlobalTimerBanner(child: child!)
            : null,
        home: const TimesheetListScreen(),
      ),
    );
  }

  testWidgets('TimesheetListScreen shows title', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2000, 3000));
    await tester.pumpWidget(createWidgetUnderTest());
    expect(find.text('Timesheets'), findsOneWidget);
  });

  testWidgets('TimesheetListScreen shows timer when running', (WidgetTester tester) async {
    when(mockTimesheetProvider.isTimerRunning).thenReturn(true);
    when(mockTimesheetProvider.isTimerActive).thenReturn(true);
    when(mockTimesheetProvider.currentDuration).thenReturn(const Duration(minutes: 5));
    when(mockTimesheetProvider.activeProjectName).thenReturn('Test Project');
    // The chip stays hidden while the splash screen is up.
    splashActive.value = false;
    addTearDown(() => splashActive.value = true);

    await tester.pumpWidget(createWidgetUnderTest(withTimerBanner: true));
    await tester.pump();

    expect(find.textContaining('00:05:00'), findsOneWidget);
    // With a timer running the FAB only offers a manual entry, not the
    // start-timer / manual choice.
    expect(find.byType(ExpandableFab), findsNothing);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
}
