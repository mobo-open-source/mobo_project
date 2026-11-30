import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobo_project/base_app/features/login/providers/login_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('LoginProvider.isValidUrl', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('accepts valid domain URLs', () {
      expect(provider.isValidUrl('odoo.example.com'), true);
      expect(provider.isValidUrl('https://odoo.example.com'), true);
      expect(provider.isValidUrl('http://odoo.example.com'), true);
      expect(provider.isValidUrl('my-server.example.org'), true);
    });

    test('accepts IP address URLs', () {
      expect(provider.isValidUrl('192.168.1.1'), true);
      expect(provider.isValidUrl('192.168.1.1:8069'), true);
      expect(provider.isValidUrl('https://10.0.0.1:8069'), true);
    });

    test('rejects empty and invalid URLs', () {
      expect(provider.isValidUrl(''), false);
      expect(provider.isValidUrl('not a url !!'), false);
    });
  });

  group('LoginProvider.extractProtocol', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('extracts https protocol', () {
      expect(provider.extractProtocol('https://odoo.example.com'), 'https://');
    });

    test('extracts http protocol', () {
      expect(provider.extractProtocol('http://odoo.example.com'), 'http://');
    });

    test('returns default protocol for plain domain', () {
      final result = provider.extractProtocol('odoo.example.com');
      expect(result, provider.selectedProtocol);
    });
  });

  group('LoginProvider.extractDomain', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('strips https:// prefix', () {
      expect(provider.extractDomain('https://odoo.example.com'), 'odoo.example.com');
    });

    test('strips http:// prefix', () {
      expect(provider.extractDomain('http://odoo.example.com'), 'odoo.example.com');
    });

    test('returns unchanged domain without protocol', () {
      expect(provider.extractDomain('odoo.example.com'), 'odoo.example.com');
    });
  });

  group('LoginProvider.getFullUrl', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('prepends protocol to plain domain', () {
      provider.urlController.text = 'odoo.example.com';
      expect(provider.getFullUrl(), '${provider.selectedProtocol}odoo.example.com');
    });

    test('returns full URL as-is when protocol is included', () {
      provider.urlController.text = 'https://odoo.example.com';
      expect(provider.getFullUrl(), 'https://odoo.example.com');

      provider.urlController.text = 'http://odoo.example.com';
      expect(provider.getFullUrl(), 'http://odoo.example.com');
    });

    test('returns empty string when URL is empty', () {
      provider.urlController.text = '';
      expect(provider.getFullUrl(), '');
    });
  });

  group('LoginProvider.clearForm', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('resets all controllers and state', () {
      provider.urlController.text = 'odoo.example.com';
      provider.emailController.text = 'user@example.com';
      provider.passwordController.text = 'test-password';
      provider.database = 'test_db';
      provider.dropdownItems.addAll(['db1', 'db2']);
      provider.urlCheck = true;
      provider.errorMessage = 'Some error';
      provider.isLoading = true;

      provider.clearForm();

      expect(provider.urlController.text, '');
      expect(provider.emailController.text, '');
      expect(provider.passwordController.text, '');
      expect(provider.database, isNull);
      expect(provider.dropdownItems, isEmpty);
      expect(provider.urlCheck, false);
      expect(provider.errorMessage, isNull);
      expect(provider.isLoading, false);
      expect(provider.isLoadingDatabases, false);
      expect(provider.disableFields, false);
    });
  });

  group('LoginProvider.setProtocol', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('updates the selected protocol', () {
      provider.setProtocol('http://');
      expect(provider.selectedProtocol, 'http://');

      provider.setProtocol('https://');
      expect(provider.selectedProtocol, 'https://');
    });
  });

  group('LoginProvider.formatError', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('maps network exception to user-friendly message', () {
      final result = provider.formatError(Exception('SocketException: network issue'));
      expect(result, contains('Network error'));
    });

    test('maps generic exception to default message', () {
      final result = provider.formatError(Exception('Unknown error'));
      expect(result, contains('Login failed'));
    });
  });

  group('LoginProvider.togglePasswordVisibility', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('toggles obscurePassword', () {
      expect(provider.obscurePassword, true);
      provider.togglePasswordVisibility();
      expect(provider.obscurePassword, false);
      provider.togglePasswordVisibility();
      expect(provider.obscurePassword, true);
    });
  });

  group('LoginProvider.setLoading', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('setting loading to true disables fields and clears error', () {
      provider.errorMessage = 'Previous error';
      provider.setLoading(true);

      expect(provider.isLoading, true);
      expect(provider.disableFields, true);
      expect(provider.errorMessage, isNull);
    });

    test('setting loading to false enables fields', () {
      provider.setLoading(true);
      provider.setLoading(false);

      expect(provider.isLoading, false);
      expect(provider.disableFields, false);
    });
  });

  group('LoginProvider.isFormReady', () {
    late LoginProvider provider;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      provider = LoginProvider();
    });

    tearDown(() {
      provider.dispose();
    });

    test('returns true when all fields are filled', () {
      provider.urlController.text = 'odoo.example.com';
      provider.emailController.text = 'user@example.com';
      provider.passwordController.text = 'test-password';
      provider.database = 'test_db';
      provider.isLoading = false;
      provider.isLoadingDatabases = false;

      expect(provider.isFormReady, true);
    });

    test('returns false when URL is empty', () {
      provider.emailController.text = 'user@example.com';
      provider.passwordController.text = 'test-password';
      provider.database = 'test_db';

      expect(provider.isFormReady, false);
    });

    test('returns false when database is null', () {
      provider.urlController.text = 'odoo.example.com';
      provider.emailController.text = 'user@example.com';
      provider.passwordController.text = 'test-password';

      expect(provider.isFormReady, false);
    });

    test('returns false when loading', () {
      provider.urlController.text = 'odoo.example.com';
      provider.emailController.text = 'user@example.com';
      provider.passwordController.text = 'test-password';
      provider.database = 'test_db';
      provider.isLoading = true;

      expect(provider.isFormReady, false);
    });
  });
}
