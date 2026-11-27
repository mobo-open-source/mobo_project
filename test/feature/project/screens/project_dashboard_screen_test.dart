import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/feature/project/screens/project_dashboard_screen.dart';
import 'package:mobo_project/feature/project/provider/task_provider.dart';
import 'package:mobo_project/base_app/core/theme/theme_provider.dart';
import 'package:mobo_project/feature/project/model/project_model.dart';
import 'package:mobo_project/feature/project/model/task_model.dart';

@GenerateNiceMocks([
  MockSpec<TaskProvider>(),
  MockSpec<ThemeProvider>(),
])
import 'project_dashboard_screen_test.mocks.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  late MockTaskProvider mockTaskProvider;
  late MockThemeProvider mockThemeProvider;

  final project = ProjectModel(
    id: 1,
    name: 'Dashboard project',
    displayName: 'Dashboard project',
    taskCount: 10,
    openTaskCount: 7,
  );

  setUp(() {
    mockTaskProvider = MockTaskProvider();
    mockThemeProvider = MockThemeProvider();

    when(mockThemeProvider.themeMode).thenReturn(ThemeMode.light);
    when(mockTaskProvider.tasks).thenReturn([
      TaskModel(id: 1, name: 'Task 1', stageName: 'New', projectId: 1),
      TaskModel(id: 2, name: 'Task 2', stageName: 'In Progress', projectId: 1),
    ]);
    when(mockTaskProvider.fetchTasks(any, forceRefresh: anyNamed('forceRefresh')))
        .thenAnswer((_) async {});
  });

  Widget createWidgetUnderTest() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TaskProvider>.value(value: mockTaskProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: mockThemeProvider),
      ],
      child: MaterialApp(
        home: ProjectDashboardScreen(project: project),
      ),
    );
  }

  testWidgets('ProjectDashboardScreen shows progress and stats', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump(); // Start loading
    await tester.pumpAndSettle();

    expect(find.text('Dashboard project Dashboard'), findsOneWidget);
    expect(find.text('30%'), findsOneWidget); // (10-7)/10 = 0.3
    expect(find.text('3 of 10 tasks completed'), findsOneWidget);
  });

  testWidgets('ProjectDashboardScreen shows stages breakdown', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Tasks by Stage'), findsOneWidget);
    expect(find.text('New'), findsOneWidget);
    expect(find.text('In Progress'), findsOneWidget);
    expect(find.text('1 tasks'), findsNWidgets(2));
  });
}
