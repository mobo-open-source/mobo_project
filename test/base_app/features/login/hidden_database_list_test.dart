import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobo_project/features/login/providers/login_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Odoo's answer to `/web/database/list` with `list_db = False`.
const _accessDenied =
    '{"jsonrpc": "2.0", "id": 1, "error": {"code": 200, '
    '"message": "Odoo Server Error", "data": '
    '{"name": "odoo.exceptions.AccessDenied", "message": '
    '"Database management functions blocked, admin disabled database '
    'listing."}}}';

/// A server that hides its database list and picks no database itself: the
/// list request gets [_accessDenied], and its login page cannot be reached.
class _HiddenListServer extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _HiddenListClient();
}

class _HiddenListClient implements HttpClient {
  @override
  Future<HttpClientRequest> postUrl(Uri url) async => _ListRequest();

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      Future<HttpClientRequest>.error(
        const SocketException('Connection refused'),
      );

  /// The rest is property setters and `close()`, none of which matter here.
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _ListRequest implements HttpClientRequest {
  @override
  final HttpHeaders headers = _Headers();

  @override
  Future<HttpClientResponse> close() async => _ListResponse();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Headers implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _ListResponse extends Stream<List<int>> implements HttpClientResponse {
  @override
  int get statusCode => 200;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    return Stream.value(utf8.encode(_accessDenied)).listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  HttpOverrides? previousOverrides;

  setUp(() {
    // Nothing remembered for the server either.
    SharedPreferences.setMockInitialValues({});
    previousOverrides = HttpOverrides.current;
    HttpOverrides.global = _HiddenListServer();
  });

  tearDown(() => HttpOverrides.global = previousOverrides);

  test('a hidden database list with nothing to fall back on is reported in '
      "Odoo's own words", () async {
    final provider = LoginProvider();
    addTearDown(provider.dispose);
    provider.urlController.text = 'erp.example.com';

    await provider.fetchDatabaseList();

    expect(
      provider.errorMessage,
      'The database manager has been disabled by the administrator',
    );
    expect(provider.urlCheck, isFalse);
    expect(provider.dropdownItems, isEmpty);
    expect(provider.serverPicksDatabase, isFalse);
    expect(provider.databaseSettled, isFalse);
  });
}
