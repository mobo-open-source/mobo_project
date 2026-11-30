import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:mobo_project/feature/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/feature/timesheet/services/gps_tracking_service.dart';
import 'package:mobo_project/base_app/core/services/odoo_session_manager.dart';
import 'package:mobo_project/base_app/core/models/appsession.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/odoo_session_manager_test.mocks.dart';

@GenerateNiceMocks([
  MockSpec<GpsTrackingService>(),
])
import 'timesheet_provider_test.mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late TimesheetProvider timesheetProvider;
  late MockOdooClient mockClient;
  late MockGpsTrackingService mockGps;

  setUp(() async {
    mockClient = MockOdooClient();
    mockGps = MockGpsTrackingService();
    SharedPreferences.setMockInitialValues({});
    OdooSessionManager.resetForTesting();
    OdooSessionManager.setClientForTesting(mockClient);
    GpsTrackingService.setInstanceForTesting(mockGps);
    
    when(mockGps.getCurrentLocation()).thenAnswer((_) async => null);
    when(mockGps.isLocationAvailable()).thenAnswer((_) async => true);
    when(mockGps.requestPermission()).thenAnswer((_) async => true);
    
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
    
    timesheetProvider = TimesheetProvider();
  });

  group('TimesheetProvider Tests', () {
    test('Timer should start correctly', () async {
      await timesheetProvider.startTimer(
        projectId: 1,
        projectName: 'Test Project',
        taskId: 1,
        taskName: 'Test Task',
      );

      expect(timesheetProvider.isTimerRunning, isTrue);
      expect(timesheetProvider.activeProjectId, 1);
      expect(timesheetProvider.activeTaskId, 1);
    });

    test('Timer should pause and resume correctly', () async {
       await timesheetProvider.startTimer(
        projectId: 1,
        projectName: 'Test Project',
      );
      
      await timesheetProvider.pauseTimer();
      expect(timesheetProvider.isTimerRunning, isFalse);
      expect(timesheetProvider.isPaused, isTrue);

      await timesheetProvider.resumeTimer();
      expect(timesheetProvider.isTimerRunning, isTrue);
      expect(timesheetProvider.isPaused, isFalse);
    });

    test('discardTimer should reset timer state', () async {
      await timesheetProvider.startTimer(projectId: 1);
      timesheetProvider.discardTimer();

      expect(timesheetProvider.isTimerRunning, isFalse);
      expect(timesheetProvider.activeProjectId, isNull);
    });
  });
}
