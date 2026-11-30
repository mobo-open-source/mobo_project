import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/feature/project/screens/project_edit_screen.dart';
import 'package:mobo_project/feature/project/provider/project_provider.dart';
import 'package:mobo_project/base_app/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/base_app/features/company/providers/company_provider.dart';
import 'package:mobo_project/base_app/core/theme/theme_provider.dart';
import 'package:mobo_project/feature/project/model/project_model.dart';

@GenerateNiceMocks([
  MockSpec<ProjectProvider>(),
  MockSpec<ProfileProvider>(),
  MockSpec<CompanyProvider>(),
  MockSpec<ThemeProvider>(),
])
import 'project_edit_screen_test.mocks.dart';

void main() {
  late MockProjectProvider mockProjectProvider;
  late MockProfileProvider mockProfileProvider;
  late MockCompanyProvider mockCompanyProvider;
  late MockThemeProvider mockThemeProvider;

  setUp(() {
    mockProjectProvider = MockProjectProvider();
    mockProfileProvider = MockProfileProvider();
    mockCompanyProvider = MockCompanyProvider();
    mockThemeProvider = MockThemeProvider();

    when(mockThemeProvider.themeMode).thenReturn(ThemeMode.light);
    when(mockCompanyProvider.selectedCompanyId).thenReturn(1);
    when(mockProfileProvider.userData).thenReturn({'id': 1, 'name': 'Test User'});
  });

  Widget createWidgetUnderTest({ProjectModel? project}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: mockProfileProvider),
        ChangeNotifierProvider<CompanyProvider>.value(value: mockCompanyProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: mockThemeProvider),
      ],
      child: MaterialApp(
        home: ProjectEditScreen(project: project),
      ),
    );
  }

  testWidgets('ProjectEditScreen shows "New Project" title when creating', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('New Project'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2)); // Name and Alias
  });

  testWidgets('ProjectEditScreen shows "Edit Project" title when editing', (WidgetTester tester) async {
    final project = ProjectModel(
      id: 1,
      name: 'Existing Project',
      displayName: 'Existing Project',
    );
    await tester.pumpWidget(createWidgetUnderTest(project: project));
    await tester.pumpAndSettle();

    expect(find.text('Edit Project'), findsOneWidget);
    expect(find.text('Existing Project'), findsOneWidget);
  });

  testWidgets('ProjectEditScreen pre-fills name field with project name when editing', (WidgetTester tester) async {
    final project = ProjectModel(
      id: 1,
      name: 'Pre-filled Project',
      displayName: 'Pre-filled Project',
    );
    await tester.pumpWidget(createWidgetUnderTest(project: project));
    await tester.pumpAndSettle();

    // Find TextFormField widget that contains the project name
    final textField = find.widgetWithText(TextFormField, 'Pre-filled Project');
    expect(textField, findsOneWidget);
  });
}
