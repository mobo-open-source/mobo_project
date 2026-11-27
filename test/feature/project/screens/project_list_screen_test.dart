import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/feature/project/screens/project_list_screen.dart';
import 'package:mobo_project/feature/project/provider/project_provider.dart';
import 'package:mobo_project/base_app/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/feature/project/model/project_model.dart';
import 'package:mobo_project/base_app/features/company/providers/company_provider.dart';
import 'package:mobo_project/base_app/core/theme/theme_provider.dart';
import 'package:mobo_project/base_app/core/services/session_service.dart';
import '../../../core/services/odoo_session_manager_test.mocks.dart';

@GenerateNiceMocks([
  MockSpec<ProjectProvider>(),
  MockSpec<CompanyProvider>(),
  MockSpec<ThemeProvider>(),
])
import 'project_list_screen_test.mocks.dart';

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

    // Setup default responses
    when(mockProjectProvider.projects).thenReturn([]);
    when(mockProjectProvider.projectStages).thenReturn([
      {'id': 1, 'name': 'New'},
    ]);
    when(mockProjectProvider.isLoading).thenReturn(false);
    when(mockProjectProvider.totalCount).thenReturn(0);
    when(mockProjectProvider.currentPage).thenReturn(0);
    when(mockProjectProvider.itemsPerPage).thenReturn(40);
    when(mockProjectProvider.selectedFilters).thenReturn({});
    when(mockProjectProvider.selectedGroupBy).thenReturn(null);
    when(mockProjectProvider.tagIds).thenReturn({});
    when(mockProjectProvider.tagMap).thenReturn({});
    
    when(mockCompanyProvider.companies).thenReturn([]);
    when(mockCompanyProvider.isLoading).thenReturn(false);
    when(mockThemeProvider.themeMode).thenReturn(ThemeMode.light);

    when(mockProjectProvider.fetchProjects(
      forceRefresh: anyNamed('forceRefresh'),
      search: anyNamed('search'),
      filters: anyNamed('filters'),
      groupBy: anyNamed('groupBy'),
      page: anyNamed('page'),
    )).thenAnswer((_) async {});

    when(mockProfileProvider.userAvatar).thenReturn(null);
    when(mockProfileProvider.isProjectManager).thenReturn(true);
    when(mockProfileProvider.fetchUserProfile(
      forceRefresh: anyNamed('forceRefresh'),
    )).thenAnswer((_) async {});
  });

  Widget createWidgetUnderTest() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ProjectProvider>.value(value: mockProjectProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: mockProfileProvider),
        ChangeNotifierProvider<CompanyProvider>.value(value: mockCompanyProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: mockThemeProvider),
        ChangeNotifierProvider<SessionService>.value(value: SessionService()),
      ],
      child: const MaterialApp(
        home: ProjectListScreen(),
      ),
    );
  }

  testWidgets('ProjectListScreen shows title and search bar', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());

    expect(find.text('Projects'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('ProjectListScreen shows projects when available', (WidgetTester tester) async {
    // Set a larger surface size to avoid overflows in test environment
    await tester.binding.setSurfaceSize(const Size(2000, 3000));
    final project = ProjectModel(
      id: 1,
      name: 'Test Project',
      displayName: 'Test Project',
      isActive: true,
    );
    when(mockProjectProvider.projects).thenReturn([project]);
    when(mockProjectProvider.totalCount).thenReturn(1);

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pumpAndSettle();

    expect(find.text('Test Project'), findsOneWidget);
  });
}
