import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobo_project/core/models/appsession.dart';
import 'package:mobo_project/core/services/connectivity_service.dart';
import 'package:mobo_project/core/services/odoo_session_manager.dart';
import 'package:mobo_project/core/services/session_expiry_handler.dart';
import 'package:mobo_project/core/services/session_service.dart';
import 'package:odoo_rpc/odoo_rpc.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A session Odoo has ended must stay ended in the app.
///
/// Odoo's Preferences → Devices → Log out deletes the device's session, and a
/// new `db_name` makes the server drop sessions of the old database. The app
/// used to answer the resulting failure by signing in again with the saved
/// password, so the browser was logged out and the app carried on.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const url = 'http://odoo.test';
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  late _Server server;
  late Map<String, String> secure;
  late int endedCalls;

  setUp(() {
    // A password is saved, so a quiet re-login would be possible. It must not
    // happen.
    secure = {
      'odoo_session_id': 'old-sid',
      'session_password_2': 'secret',
      'session_password_username_admin': 'secret',
    };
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
    server = _Server();
    endedCalls = 0;
    OdooSessionManager.setSessionExpiredCallback(() async => endedCalls++);
  });

  tearDown(() {
    OdooSessionManager.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<T> online<T>(Future<T> Function() body) =>
      http.runWithClient(body, () => MockClient(server.handle));

  /// Signs user 2 in to database `demo` with session `old-sid`.
  void login() {
    final session = AppSessionData(
      odooSession: _session('old-sid', 'demo'),
      password: 'secret',
      serverUrl: url,
      database: 'demo',
    );
    OdooSessionManager.setSessionForTesting(session);
    OdooSessionManager.setClientForTesting(
      OdooClient(url, sessionId: session.odooSession),
    );
  }

  Future<dynamic> readUser() => OdooSessionManager.safeCallKwWithoutCompany({
    'model': 'res.users',
    'method': 'read',
    'args': [
      [2],
      ['id'],
    ],
    'kwargs': {},
  });

  group('a call on a session the server ended', () {
    test('signs out, and never signs in again by password', () {
      return online(() async {
        login();
        server.callKw = _Answer.sessionExpired;
        server.sessionInfo = _Answer.sessionExpired;

        await expectLater(readUser(), throwsA(isA<SessionEndedException>()));

        expect(endedCalls, 1);
        expect(server.paths, isNot(contains('/web/session/authenticate')));
      });
    });

    test('a 404 page once db_name moved the server is an ended session', () {
      return online(() async {
        login();
        server.callKw = _Answer.notFoundPage;
        server.sessionInfo = _Answer.notFoundPage;

        await expectLater(readUser(), throwsA(isA<SessionEndedException>()));
        expect(endedCalls, 1);
        expect(server.paths, isNot(contains('/web/session/authenticate')));
      });
    });

    test('a 404 page while Odoo has no database keeps the user in', () {
      return online(() async {
        login();
        server.callKw = _Answer.notFoundPage;
        server.sessionInfo = _Answer.notFoundPage;
        server.healthy = false;

        await expectLater(
          readUser(),
          throwsA(isA<ServerUnreachableException>()),
        );
        expect(endedCalls, 0);
        expect(OdooSessionManager.getCachedSessionSync(), isNotNull);
      });
    });

    test('concurrent failures ask the server once and sign out once', () {
      return online(() async {
        login();
        server.callKw = _Answer.notFoundPage;
        server.sessionInfo = _Answer.notFoundPage;

        final calls = [readUser(), readUser(), readUser()];
        for (final call in calls) {
          await expectLater(call, throwsA(isA<SessionEndedException>()));
        }
        expect(endedCalls, 1);
        expect(
          // One check: a 404 is asked again once Odoo says it is healthy.
          server.paths.where((p) => p == '/web/session/get_session_info'),
          hasLength(2),
        );
      });
    });

    test('signs out of that account only, without ending it in Odoo', () {
      return online(() async {
        SharedPreferences.setMockInitialValues({
          'isLoggedIn': true,
          'lastServerUrl': url,
          'lastDatabase': 'demo',
          'stored_accounts': [
            jsonEncode({'userId': 9, 'database': 'other', 'url': url}),
          ],
        });
        secure['password_9_other'] = 'other-secret';
        SessionExpiryHandler.init();
        login();
        server.callKw = _Answer.sessionExpired;
        server.sessionInfo = _Answer.sessionExpired;

        await expectLater(readUser(), throwsA(isA<SessionEndedException>()));
        await pumpEventQueue();

        expect(await OdooSessionManager.getCurrentSession(), isNull);
        expect(secure, isNot(contains('odoo_session_id')));
        expect(secure, isNot(contains('session_password_2')));
        expect(secure['password_9_other'], 'other-secret');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getBool('isLoggedIn'), isNull);
        expect(prefs.getStringList('stored_accounts'), hasLength(1));
        expect(prefs.getString('lastServerUrl'), url);
        expect(prefs.getString('lastDatabase'), 'demo');
        expect(server.destroyed, isEmpty);
        expect(server.paths, isNot(contains('/web/session/authenticate')));
      });
    });

    test('inside withoutEndingSession it throws but keeps the user in', () {
      return online(() async {
        login();
        server.callKw = _Answer.sessionExpired;
        server.sessionInfo = _Answer.sessionExpired;

        await expectLater(
          OdooSessionManager.withoutEndingSession(readUser),
          throwsA(isA<SessionEndedException>()),
        );
        expect(endedCalls, 0);
        expect(OdooSessionManager.getCachedSessionSync(), isNotNull);
        // The dead session's new, anonymous cookie is not kept.
        expect(secure['odoo_session_id'], 'old-sid');
      });
    });
  });

  group('a call on a live session', () {
    test('is retried once after the server confirms the session', () {
      return online(() async {
        login();
        server.callKw = _Answer.htmlOnce;

        expect(await readUser(), [
          {'id': 2},
        ]);
        expect(endedCalls, 0);
        expect(
          server.paths.where((p) => p.startsWith('/web/dataset/call_kw')),
          hasLength(2),
        );
        expect(server.paths, isNot(contains('/web/session/authenticate')));
      });
    });

    test('an unreachable server signs no one out', () {
      return online(() async {
        login();
        server.callKw = _Answer.sessionExpired;
        server.sessionInfo = _Answer.unreachable;

        await expectLater(readUser(), throwsA(isA<SocketException>()));
        expect(endedCalls, 0);
        expect(OdooSessionManager.getCachedSessionSync(), isNotNull);
      });
    });

    test('an ordinary server error does not question the session', () {
      return online(() async {
        login();
        server.callKw = _Answer.serverError;

        await expectLater(readUser(), throwsA(isA<OdooException>()));
        expect(server.paths, isNot(contains('/web/session/get_session_info')));
        expect(endedCalls, 0);
      });
    });
  });

  group('verifySession', () {
    test('signs out when the server no longer has the session', () {
      return online(() async {
        login();
        server.sessionInfo = _Answer.sessionExpired;

        await OdooSessionManager.verifySession();
        expect(endedCalls, 1);
      });
    });

    test('leaves a live session alone', () {
      return online(() async {
        login();

        await OdooSessionManager.verifySession();
        expect(endedCalls, 0);
        expect(server.paths, ['/web/session/get_session_info']);
      });
    });

    test('ignores an unreachable server', () {
      return online(() async {
        login();
        server.sessionInfo = _Answer.unreachable;

        await OdooSessionManager.verifySession();
        expect(endedCalls, 0);
      });
    });

    test('does nothing when nobody is signed in', () {
      return online(() async {
        secure.clear();

        await OdooSessionManager.verifySession();
        expect(server.paths, isEmpty);
        expect(endedCalls, 0);
      });
    });
  });

  group('a rotated session id', () {
    test('is stored, so later clients and launches use it', () {
      return online(() async {
        login();
        server.setCookie = 'session_id=new-sid; HttpOnly; Path=/';

        await readUser();

        expect(OdooSessionManager.getCachedSessionSync()?.sessionId, 'new-sid');
        expect(secure['odoo_session_id'], 'new-sid');
        expect(await OdooSessionManager.liveSessionId(), 'new-sid');
      });
    });

    test('is the one the logout ends in Odoo', () {
      return online(() async {
        login();
        server.setCookie = 'session_id=new-sid; HttpOnly; Path=/';
        await readUser();
        server.setCookie = null;

        await SessionService.instance.logout();
        await pumpEventQueue();

        expect(server.destroyed, hasLength(1));
        expect(server.destroyed.single, contains('session_id=new-sid'));
        expect(OdooSessionManager.getCachedSessionSync(), isNull);
        expect(endedCalls, 0);
      });
    });
  });

  test('logout does not wait for an unreachable server', () {
    return online(() async {
      login();
      server.destroy = _Answer.unreachable;

      await SessionService.instance.logout();
      await pumpEventQueue();

      expect(server.paths, contains('/web/session/destroy'));
      expect(OdooSessionManager.getCachedSessionSync(), isNull);
    });
  });
}

OdooSession _session(String id, String db) => OdooSession(
  id: id,
  userId: 2,
  partnerId: 3,
  companyId: 1,
  allowedCompanies: const [],
  userLogin: 'admin',
  userName: 'Admin',
  userLang: 'en_US',
  userTz: 'UTC',
  isSystem: true,
  dbName: db,
  serverVersion: '18',
);

enum _Answer {
  ok,
  sessionExpired,
  notFoundPage,
  htmlOnce,
  serverError,
  unreachable,
}

/// Fake Odoo server that records the paths asked for.
class _Server {
  _Answer callKw = _Answer.ok;
  _Answer sessionInfo = _Answer.ok;
  _Answer destroy = _Answer.ok;

  /// Whether Odoo can reach its database, as its health page tells.
  bool healthy = true;

  /// `Set-Cookie` header to attach to `call_kw` answers.
  String? setCookie;

  final paths = <String>[];

  /// `Cookie` header of every `/web/session/destroy` request.
  final destroyed = <String?>[];

  Future<http.Response> handle(http.Request request) async {
    final path = request.url.path;
    paths.add(path);
    if (path == '/web/session/destroy') {
      destroyed.add(request.headers['Cookie']);
      return _answer(destroy, null);
    }
    if (path == '/web/session/get_session_info') {
      return _answer(sessionInfo, {'uid': 2, 'db': 'demo'});
    }
    if (path.startsWith('/web/dataset/call_kw')) {
      final answer = callKw;
      if (answer == _Answer.htmlOnce) {
        callKw = _Answer.ok;
      }
      return _answer(answer, [
        {'id': 2},
      ], setCookie: setCookie);
    }
    if (path == '/web/health') {
      return http.Response(
        jsonEncode({'status': healthy ? 'pass' : 'fail'}),
        healthy ? 200 : 500,
      );
    }
    return http.Response('not found', 404);
  }

  Future<http.Response> _answer(
    _Answer answer,
    Object? result, {
    String? setCookie,
  }) async {
    switch (answer) {
      case _Answer.ok:
        return _json({'result': result}, setCookie: setCookie);
      case _Answer.sessionExpired:
        return _json({
          'error': {'code': 100, 'message': 'Odoo Session Expired'},
        }, setCookie: 'session_id=anonymous-sid; HttpOnly; Path=/');
      case _Answer.notFoundPage:
        return http.Response(
          '<html><body>404 Not Found</body></html>',
          404,
          headers: {'content-type': 'text/html'},
        );
      case _Answer.htmlOnce:
        return http.Response(
          '<html><body>Login</body></html>',
          200,
          headers: {'content-type': 'text/html'},
        );
      case _Answer.serverError:
        return _json({
          'error': {
            'code': 200,
            'message': 'Odoo Server Error',
            'data': {'message': 'The end date must follow the start date.'},
          },
        });
      case _Answer.unreachable:
        throw const SocketException('Connection refused');
    }
  }

  http.Response _json(Map<String, dynamic> body, {String? setCookie}) =>
      http.Response(
        jsonEncode({'jsonrpc': '2.0', 'id': 1, ...body}),
        200,
        headers: {
          'content-type': 'application/json',
          if (setCookie != null) 'set-cookie': setCookie,
        },
      );
}
