import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:mobo_project/base_app/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/base_app/core/services/odoo_session_manager.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:mobo_project/base_app/core/models/appsession.dart';

@GenerateNiceMocks([
  MockSpec<OdooSessionManager>(),
  MockSpec<Connectivity>(),
])
import 'profile_provider_test.mocks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProfileProvider profileProvider;
  late MockConnectivity mockConnectivity;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    mockConnectivity = MockConnectivity();
    
    // Connectivity stub
    when(mockConnectivity.onConnectivityChanged).thenAnswer((_) => Stream.value([ConnectivityResult.wifi]));
    
    profileProvider = ProfileProvider();
  });

  group('ProfileProvider Tests', () {
    test('loadCachedUser loads data from SharedPreferences', () async {
      final userData = {'id': 1, 'name': 'Test User', 'image_1920': 'false'};
      SharedPreferences.setMockInitialValues({
        'user_profile': jsonEncode(userData),
      });

      await profileProvider.loadCachedUser();

      expect(profileProvider.userData, isNotNull);
      expect(profileProvider.userData!['name'], 'Test User');
      expect(profileProvider.isLoading, false);
    });

    test('normalizeForEdit handles null and boolean values', () {
      expect(profileProvider.normalizeForEdit(null), '');
      expect(profileProvider.normalizeForEdit(true), 'true');
      expect(profileProvider.normalizeForEdit(false), '');
      expect(profileProvider.normalizeForEdit('false'), '');
      expect(profileProvider.normalizeForEdit('  Hello  '), 'Hello');
    });

    test('logout clears SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({
        'user_profile': 'some-data',
      });
      
      await profileProvider.logout();
      
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('user_profile'), isNull);
    });
  });
}
