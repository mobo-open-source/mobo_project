import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobo_project/features/project/provider/task_provider.dart';
import 'package:mobo_project/features/project/model/task_model.dart';
import 'package:mobo_project/core/services/odoo_session_manager.dart';
import 'package:mobo_project/core/models/appsession.dart';
import '../../../core/services/odoo_session_manager_test.mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TaskProvider taskProvider;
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
    
    taskProvider = TaskProvider();
  });

  group('TaskProvider Tests', () {
    test('initial state should be empty', () {
      expect(taskProvider.tasks, isEmpty);
      expect(taskProvider.isLoading, isFalse);
    });

    test('fetchAllTasks updates tasks list on success (Odoo 18)', () async {
      final mockTasks = [
        {'id': 1, 'name': 'Task 1', 'project_id': [1, 'Project A'], 'active': true, 'user_ids': [1]},
        {'id': 2, 'name': 'Task 2', 'project_id': [1, 'Project A'], 'active': true, 'user_ids': [1]},
      ];

      when(mockClient.callKw(any)).thenAnswer((invocation) async {
        final payload = invocation.positionalArguments[0] as Map<String, dynamic>;
        final method = payload['method'];
        final model = payload['model'];
        if (model == 'project.task' && method == 'fields_get') {
          return {'user_ids': {'type': 'many2many'}};
        }
        if (model == 'project.task' && method == 'search') {
          return [1, 2];
        }
        if (model == 'project.task' && method == 'read') {
          return mockTasks;
        }
        if (model == 'project.task' && method == 'search_read') {
          return mockTasks;
        }
        if (method == 'search_count') {
          return 2;
        }
        if (model == 'res.users' || model == 'project.tags') {
          return [];
        }
        return [];
      });

      await taskProvider.fetchAllTasks();

      expect(taskProvider.tasks.length, 2);
      expect(taskProvider.tasks[0].name, 'Task 1');
      expect(taskProvider.totalCount, 2);
      expect(taskProvider.isLoading, isFalse);
    });

    test('createTask calls Odoo and returns the new id on success', () async {
      when(mockClient.callKw(any)).thenAnswer((invocation) async {
        final payload = invocation.positionalArguments[0] as Map<String, dynamic>;
        if (payload['method'] == 'create' && payload['model'] == 'project.task') {
          return 101; // New task ID
        }
        return null;
      });

      final newId = await taskProvider.createTask({
        'name': 'New Task',
        'project_id': 1,
      });

      expect(newId, 101);
      // Verify normalization happened (user_id -> user_ids for example if I had user_id in input)
    });

    test('paging updates currentPage and fetches data', () async {
      // Setup initial fetch — return enough task IDs so nextPage has pages to advance.
      when(mockClient.callKw(any)).thenAnswer((invocation) async {
        final payload = invocation.positionalArguments[0] as Map<String, dynamic>;
        final method = payload['method'];
        final model = payload['model'];
        if (model == 'project.task' && method == 'fields_get') {
          return {'user_ids': {'type': 'many2many'}};
        }
        if (model == 'project.task' && method == 'search') {
          return List<int>.generate(100, (i) => i + 1);
        }
        if (model == 'project.task' && method == 'read') {
          return List<Map<String, dynamic>>.generate(100, (i) => {
            'id': i + 1,
            'name': 'Task ${i + 1}',
            'active': true,
          });
        }
        if (method == 'search_count') return 100;
        return [];
      });

      await taskProvider.fetchAllTasks();
      expect(taskProvider.currentPage, 0);

      await taskProvider.nextPage();
      expect(taskProvider.currentPage, 1);

      await taskProvider.previousPage();
      expect(taskProvider.currentPage, 0);
    });

    test('fetchAllTasks handles errors gracefully', () async {
      // Mock all attempts to fail
      when(mockClient.callKw(any)).thenThrow(Exception('RPC Error'));

      await taskProvider.fetchAllTasks();

      expect(taskProvider.errorMessage, contains('RPC Error'));
      expect(taskProvider.isLoading, isFalse);
    });

    test('TaskModel fromOdoo handles Odoo 18 states', () {
      final json = {
        'id': 1,
        'name': 'Test Task',
        'state': '01_in_progress', // Odoo 18 state
        'kanban_state': 'normal',
      };
      
      final task = TaskModel.fromOdoo(json);
      expect(task.kanbanState, 'normal');
      
      final jsonBlocked = {
        'id': 2,
        'name': 'Blocked Task',
        'state': '02_changes_requested',
      };
      final taskBlocked = TaskModel.fromOdoo(jsonBlocked);
      expect(taskBlocked.kanbanState, 'blocked');
    });
  });
}
