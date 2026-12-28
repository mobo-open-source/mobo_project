import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:mobo_project/features/project/provider/project_provider.dart';
import 'package:mobo_project/core/services/odoo_session_manager.dart';
import 'package:mobo_project/core/models/appsession.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/odoo_session_manager_test.mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProjectProvider projectProvider;
  late MockOdooClient mockClient;

  setUp(() async {
    mockClient = MockOdooClient();
    SharedPreferences.setMockInitialValues({'userId': 1});
    OdooSessionManager.resetForTesting();
    OdooSessionManager.setClientForTesting(mockClient);
    // A mock client carries no session of its own.
    when(mockClient.sessionId).thenReturn(null);
    
    // Mock session
    final mockSession = AppSessionData(
      odooSession: OdooSession(
        id: '123',
        dbName: 'test_db',
        userId: 1,
        partnerId: 1,
        companyId: 1,
        allowedCompanies: [],
        userLogin: 'user@example.com',
        userName: 'Admin',
        userLang: 'en_US',
        userTz: 'UTC',
        isSystem: true,
        serverVersion: '17.0',
      ),
      password: 'test-password',
      serverUrl: 'https://odoo.example.com/',
      database: 'test_db',
    );
    OdooSessionManager.setSessionForTesting(mockSession);
    
    projectProvider = ProjectProvider();
  });

  group('ProjectProvider Tests', () {
    test('initial state should be empty', () {
      expect(projectProvider.projects, isEmpty);
      expect(projectProvider.isLoading, isFalse);
    });

    test('fetchProjects should update projects list on success', () async {
      final mockProjects = [
        {'id': 1, 'name': 'Project A', 'display_name': 'Project A', 'active': true, 'tag_ids': []},
        {'id': 2, 'name': 'Project B', 'display_name': 'Project B', 'active': true, 'tag_ids': []},
      ];

      when(mockClient.callKw(any)).thenAnswer((invocation) async {
        final payload = invocation.positionalArguments[0] as Map<String, dynamic>;
        if (payload['method'] == 'search_read' && payload['model'] == 'project.project') {
          return mockProjects;
        }
        if (payload['method'] == 'search_count') {
          return 2;
        }
        return [];
      });

      await projectProvider.fetchProjects();

      expect(projectProvider.projects.length, 2);
      expect(projectProvider.projects[0].name, 'Project A');
      expect(projectProvider.isLoading, isFalse);
    });

    test('fetchProjects should handle errors gracefully', () async {
      when(mockClient.callKw(any)).thenThrow(Exception('RPC Error'));

      await projectProvider.fetchProjects();

      expect(projectProvider.error, isNotNull);
      expect(projectProvider.isLoading, isFalse);
    });

    test('fetchProjects should handle Odoo 18 user_ids field', () async {
      final mockProjects = [
        {
          'id': 1, 
          'name': 'Odoo 18 Project', 
          'display_name': 'Odoo 18 Project', 
          'active': true, 
          'user_ids': [1], // Odoo 18 uses user_ids
          'tag_ids': []
        },
      ];

      when(mockClient.callKw(any)).thenAnswer((invocation) async {
        final payload = invocation.positionalArguments[0] as Map<String, dynamic>;
        if (payload['method'] == 'search_read') return mockProjects;
        if (payload['method'] == 'search_count') return 1;
        return [];
      });

      await projectProvider.fetchProjects();

      expect(projectProvider.projects.length, 1);
      expect(projectProvider.projects[0].name, 'Odoo 18 Project');
    });
  });
}
