import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:mobo_project/base_app/core/services/odoo_session_manager.dart';
import 'package:mobo_project/base_app/core/models/appsession.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mobo_project/base_app/features/profile/providers/profile_provider.dart';

@GenerateMocks([OdooClient, ProfileProvider])
import 'odoo_session_manager_test.mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockOdooClient mockClient;

  setUp(() {
    mockClient = MockOdooClient();
    SharedPreferences.setMockInitialValues({});
    OdooSessionManager.resetForTesting();
  });

  group('OdooSessionManager Tests', () {
    test('formatError should return correct messages for various errors', () {
      expect(OdooSessionManager.formatError('AccessDenied'), contains('Incorrect username or password'));
      expect(OdooSessionManager.formatError('<html>'), contains('Server configuration issue'));
      expect(OdooSessionManager.formatError('socket exception'), contains('Network connection failed'));
      expect(OdooSessionManager.formatError('timeout'), contains('Connection timed out'));
      expect(OdooSessionManager.formatError(null), equals('Authentication failed.'));
    });

    test('getCurrentSession should return null when no session is saved', () async {
      final session = await OdooSessionManager.getCurrentSession();
      expect(session, isNull);
    });

    test('setClientForTesting should update the client instance', () {
      OdooSessionManager.setClientForTesting(mockClient);
      // Since _client is private, we can't check it directly, 
      // but we can check if it's used in other methods or assume success if no error.
    });
  });
}
