import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/feature/project/screens/project_detail_screen.dart';
import 'package:mobo_project/feature/project/provider/project_provider.dart';
import 'package:mobo_project/feature/project/provider/task_provider.dart';
import 'package:mobo_project/base_app/core/theme/theme_provider.dart';
import 'package:mobo_project/feature/project/model/project_model.dart';

@GenerateNiceMocks([
  MockSpec<ProjectProvider>(),
  MockSpec<TaskProvider>(),
  MockSpec<ThemeProvider>(),
])
import 'project_detail_screen_test.mocks.dart';

void main() {
  late MockProjectProvider mockProjectProvider;
  late MockTaskProvider mockTaskProvider;
  late MockThemeProvider mockThemeProvider;

  final project = ProjectModel(
    id: 1,
    name: 'Test Project',
    displayName: 'Test Project',
    taskCount: 10,
    openTaskCount: 5,
    milestoneCount: 4,
    milestoneCountReached: 2,
    allowMilestones: true,
  );

  setUp(() {
    mockProjectProvider = MockProjectProvider();
    mockTaskProvider = MockTaskProvider();
    mockThemeProvider = MockThemeProvider();

    when(mockThemeProvider.themeMode).thenReturn(ThemeMode.light);
    when(mockTaskProvider.fetchMessages(any, model: anyNamed('model')))
        .thenAnswer((_) async => []);
  });

  Widget createWidgetUnderTest() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
        ChangeNotifierProvider<TaskProvider>.value(value: mockTaskProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: mockThemeProvider),
      ],
      child: MaterialApp(
        home: ProjectDetailScreen(project: project),
      ),
    );
  }

  testWidgets('ProjectDetailScreen shows project title and stats', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('Test Project'), findsWidgets); // Title and Hero card
    expect(find.text('5'), findsNWidgets(2)); // Open tasks in hero AND grid
    expect(find.text('50%'), findsOneWidget); // Progress
  });

  testWidgets('ProjectDetailScreen shows collaboration section', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('Collaboration'), findsOneWidget);
    expect(find.text('No messages yet'), findsOneWidget);
  });
}
