import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobo_project/core/services/connectivity_service.dart';
import 'package:mobo_project/core/services/odoo_session_manager.dart';
import 'package:mobo_project/features/login/providers/login_provider.dart';
import 'package:mobo_project/features/login/services/odoo_server_database.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A server that hides its database list but picks its own database is signed
/// into once: the session Odoo's login form opens is the app's sign-in, so the
/// account shows once in Odoo's Devices list.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const url = 'https://erp.example.com';
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late _Server server;
  late Map<String, String> secure;

  setUp(() {
    secure = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          final args = (call.arguments as Map?) ?? const {};
          final key = args['key'] as String?;
          switch (call.method) {
            case 'read':
              return secure[key];
            case 'write':
              secure[key!] = args['value'] as String;
              return null;
            case 'delete':
              secure.remove(key);
              return null;
            case 'deleteAll':
              secure.clear();
              return null;
            case 'readAll':
              return Map<String, String>.from(secure);
            case 'containsKey':
              return secure.containsKey(key);
          }
          return null;
        });
    SharedPreferences.setMockInitialValues({});
    OdooSessionManager.resetForTesting();
    ConnectivityService.assumeReachableForTesting = true;
    server = _Server();
  });

  tearDown(() {
    ConnectivityService.assumeReachableForTesting = false;
    OdooSessionManager.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  LoginProvider newProvider() {
    final provider = LoginProvider()
      ..serverPicksDatabase = true
      ..databaseSettled = true;
    provider.urlController.text = 'erp.example.com';
    provider.emailController.text = 'admin';
    provider.passwordController.text = 'secret';
    return provider;
  }

  Future<bool> login(WidgetTester tester, LoginProvider provider) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Form(key: provider.formKey, child: const SizedBox()),
      ),
    );
    final context = tester.element(find.byType(Form));
    final result = await tester.runAsync(
      () => http.runWithClient(
        () => provider.login(context),
        () => MockClient(server.handle),
      ),
    );
    return result!;
  }

  testWidgets('signs in once, through the login form, and keeps that session', (
    tester,
  ) async {
    final provider = newProvider();
    addTearDown(provider.dispose);

    expect(await login(tester, provider), isTrue);

    expect(server.count('POST /web/login'), 1);
    expect(server.count('POST /web/session/authenticate'), 0);
    expect(server.count('POST /web/session/destroy'), 0);
    expect(server.sessionInfoCookies, everyElement('session_id=form-sid'));

    final session = OdooSessionManager.getCachedSessionSync()!;
    expect(session.odooSession.id, 'form-sid');
    expect(session.database, 'picked');
    expect(session.odooSession.userId, 2);
    expect(secure['odoo_session_id'], 'form-sid');
    expect(provider.database, 'picked');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('database'), 'picked');
    expect(await OdooServerDatabase.rememberedDatabase(url), 'picked');
  });

  testWidgets("shows Odoo's refusal and signs in no further", (tester) async {
    server.refuse = true;
    final provider = newProvider();
    addTearDown(provider.dispose);

    expect(await login(tester, provider), isFalse);

    expect(
      provider.errorMessage,
      'Incorrect email or password. Please check your login credentials.',
    );
    expect(server.count('POST /web/session/authenticate'), 0);
    expect(OdooSessionManager.getCachedSessionSync(), isNull);
  });

  test('an added account adopts the login-form session too', () async {
    final provider = newProvider();
    addTearDown(provider.dispose);

    final session = await http.runWithClient(() async {
      final signIn = await provider.signInOnServerDatabase(
        serverUrl: url,
        login: 'admin',
        password: 'secret',
      );
      return OdooSessionManager.authenticate(
        serverUrl: url,
        database: signIn.database,
        username: 'admin',
        password: 'secret',
        sessionId: signIn.sessionId,
      );
    }, () => MockClient(server.handle));

    expect(session!.odooSession.id, 'form-sid');
    expect(session.database, 'picked');
    expect(server.count('POST /web/login'), 1);
    expect(server.count('POST /web/session/authenticate'), 0);
    expect(server.count('POST /web/session/destroy'), 0);
    expect(await OdooServerDatabase.rememberedDatabase(url), 'picked');
  });
}

/// Odoo with `list_db = False` and `db_name = picked`.
class _Server {
  /// Whether the login form refuses the password.
  bool refuse = false;

  final requests = <String>[];

  /// `Cookie` header of every `/web/session/get_session_info` request.
  final sessionInfoCookies = <String?>[];

  int count(String request) => requests.where((r) => r == request).length;

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    requests.add('${request.method} $path');
    if (path == '/web/login' && request.method == 'GET') {
      return http.Response(
        '<form><input type="hidden" name="csrf_token" value="tok"/></form>',
        200,
        headers: {'set-cookie': 'session_id=page-sid; Path=/; HttpOnly'},
      );
    }
    if (path == '/web/login') {
      if (refuse) {
        return http.Response(
          '<p class="alert alert-danger">Wrong login/password</p>',
          200,
        );
      }
      return http.Response(
        '',
        303,
        headers: {
          'location': '/odoo',
          'set-cookie':
              'session_id=form-sid; Expires=Wed, 21 Oct 2027 07:28:00 GMT; '
              'Path=/; HttpOnly',
        },
      );
    }
    if (path == '/web/session/get_session_info') {
      sessionInfoCookies.add(request.headers['Cookie']);
      return _json({
        'uid': 2,
        'partner_id': 3,
        'db': 'picked',
        'username': 'admin',
        'name': 'Mitchell Admin',
        'user_context': {'lang': 'en_US', 'tz': 'Europe/Brussels'},
        'is_system': true,
        'server_version': '18.0',
        'company_id': 1,
      });
    }
    if (path.startsWith('/web/dataset/call_kw')) {
      return _json([
        {
          'company_id': [1, 'YourCompany'],
          'company_ids': [1],
        },
      ]);
    }
    if (path == '/web/session/authenticate' || path == '/web/session/destroy') {
      return _json(true);
    }
    return http.Response('not found', 404);
  }

  http.Response _json(Object? result) => http.Response(
    jsonEncode({'jsonrpc': '2.0', 'id': null, 'result': result}),
    200,
    headers: {'content-type': 'application/json'},
  );
}
