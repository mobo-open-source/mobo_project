import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/features/project/screens/task_edit_screen.dart';
import 'package:mobo_project/features/project/provider/task_provider.dart';
import 'package:mobo_project/features/project/provider/project_provider.dart';
import 'package:mobo_project/core/theme/theme_provider.dart';
import 'package:mobo_project/features/project/model/task_model.dart';
import 'package:mobo_project/features/project/model/project_model.dart';

@GenerateNiceMocks([
  MockSpec<TaskProvider>(),
  MockSpec<ProjectProvider>(),
  MockSpec<ThemeProvider>(),
])
import 'task_edit_screen_test.mocks.dart';

void main() {
  late MockTaskProvider mockTaskProvider;
  late MockProjectProvider mockProjectProvider;
  late MockThemeProvider mockThemeProvider;

  setUp(() {
    mockTaskProvider = MockTaskProvider();
    mockProjectProvider = MockProjectProvider();
    mockThemeProvider = MockThemeProvider();

    // Setup default responses
    when(mockProjectProvider.projects).thenReturn([
      ProjectModel(id: 1, name: 'Project A', displayName: 'Project A'),
    ]);
    
    when(mockTaskProvider.fetchUsers()).thenAnswer((_) async => [
      {'id': 1, 'name': 'User A'},
    ]);
    when(mockTaskProvider.fetchTags()).thenAnswer((_) async => [
      {'id': 1, 'name': 'Tag A', 'color': 1},
    ]);
    when(mockTaskProvider.fetchStages(any)).thenAnswer((_) async => [
      {'id': 1, 'name': 'Stage A'},
    ]);
    when(mockTaskProvider.fetchTasksForLookup(any)).thenAnswer((_) async => []);

    when(mockThemeProvider.themeMode).thenReturn(ThemeMode.light);
  });

  Widget createWidgetUnderTest({TaskModel? task, ProjectModel? project}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<TaskProvider>.value(value: mockTaskProvider),
        ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: mockThemeProvider),
      ],
      child: MaterialApp(
        home: TaskEditScreen(task: task, project: project),
      ),
    );
  }

  testWidgets('TaskEditScreen shows "New Task" title when creating', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('New Task'), findsOneWidget);
    // Required field: the label carries the red " *" marker.
    expect(find.text('Task Title *'), findsOneWidget);
  });

  testWidgets('TaskEditScreen shows "Edit Task" title when editing', (WidgetTester tester) async {
    final task = TaskModel(
      id: 1,
      name: 'Existing Task',
      projectId: 1,
    );
    await tester.pumpWidget(createWidgetUnderTest(task: task));
    await tester.pumpAndSettle();

    expect(find.text('Edit Task'), findsOneWidget);
    expect(find.text('Existing Task'), findsOneWidget);
  });
}
