import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobo_project/core/services/device_user_agent.dart';
import 'package:mobo_project/core/services/odoo_session_manager.dart';

/// Odoo's Preferences → Security → Devices list names a device from the
/// `User-Agent` of its requests, so every request to Odoo carries
/// [DeviceUserAgent.value] instead of Dart's `Dart/3.x (dart:io)`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DeviceUserAgent.build', () {
    test('the moto g45 5G reads as the app, then the phone', () {
      final ua = DeviceUserAgent.build(
        platform: DevicePlatform.android,
        osVersion: '15',
        model: 'Motorola moto g45 5G',
        appVersion: '1.0.0',
      );
      expect(
        ua,
        'MoboProject/1.0.0 (Linux; Android 15; Motorola moto g45 5G) '
        'Mozilla/5.0',
      );
      expect(DeviceUserAgent.odooReads(ua), ('android', 'mozilla'));
    });

    test('iPhone: Odoo reads "Iphone Mozilla"', () {
      final ua = DeviceUserAgent.build(
        platform: DevicePlatform.iphone,
        osVersion: '17.5',
        model: 'iPhone 15 Pro',
        appVersion: '1.0.0',
      );
      expect(
        ua,
        'MoboProject/1.0.0 (iPhone; iOS 17.5; iPhone 15 Pro) Mozilla/5.0',
      );
      expect(DeviceUserAgent.odooReads(ua), ('iphone', 'mozilla'));
    });

    test('iPad: Odoo reads "Ipad Mozilla"', () {
      final ua = DeviceUserAgent.build(
        platform: DevicePlatform.ipad,
        osVersion: '17.5',
        model: 'iPad Air',
        appVersion: '1.0.0',
      );
      expect(ua, 'MoboProject/1.0.0 (iPad; iPadOS 17.5; iPad Air) Mozilla/5.0');
      expect(DeviceUserAgent.odooReads(ua), ('ipad', 'mozilla'));
    });

    test('a model Odoo would read as a browser is left out', () {
      final ua = DeviceUserAgent.build(
        platform: DevicePlatform.android,
        osVersion: '14',
        model: 'Motorola Edge 40',
        appVersion: '1.0.0',
      );
      expect(ua, isNot(contains('Edge')));
      expect(ua, 'MoboProject/1.0.0 (Linux; Android 14) Mozilla/5.0');
      expect(DeviceUserAgent.odooReads(ua), ('android', 'mozilla'));
    });

    test('a model Odoo would read as another platform is left out', () {
      final ua = DeviceUserAgent.build(
        platform: DevicePlatform.android,
        model: 'Studios Phone',
      );
      expect(ua, isNot(contains('Studios')));
      expect(DeviceUserAgent.odooReads(ua), ('android', 'mozilla'));
    });

    test('characters that could break the header are removed', () {
      final ua = DeviceUserAgent.build(
        platform: DevicePlatform.android,
        model: 'Pixel (7);\r\nX-Evil: 1',
      );
      expect(ua, isNot(contains('\n')));
      expect(ua, isNot(contains('\r')));
      expect(ua, isNot(contains(':')));
      expect('('.allMatches(ua).length, 1);
      expect(DeviceUserAgent.odooReads(ua), ('android', 'mozilla'));
    });

    test('the value opens with the app token', () {
      expect(DeviceUserAgent.value, startsWith('MoboProject'));
      expect(DeviceUserAgent.value, endsWith('Mozilla/5.0'));
    });
  });

  group('DeviceUserAgent.odooReads matches Odoo on real browsers', () {
    test('Chrome on Linux', () {
      expect(
        DeviceUserAgent.odooReads(
          'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
          '(KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36',
        ),
        ('linux', 'chrome'),
      );
    });

    test("Dart's default client is unknown to Odoo", () {
      expect(DeviceUserAgent.odooReads('Dart/3.11 (dart:io)'), (null, null));
    });
  });

  group('requests to Odoo carry the device user agent', () {
    const url = 'http://odoo.test';

    setUp(OdooSessionManager.resetForTesting);
    tearDown(OdooSessionManager.resetForTesting);

    test('the session manager\'s odoo_rpc client', () async {
      final seen = <String, String?>{};
      await http.runWithClient(
        () => OdooSessionManager.endServerSession(
          url: url,
          database: 'demo',
          sessionId: 'sid',
        ),
        () => MockClient((request) async {
          seen[request.url.path] = request.headers['user-agent'];
          return http.Response(
            '{"jsonrpc": "2.0", "id": 1, "result": null}',
            200,
            headers: {'content-type': 'application/json'},
          );
        }),
      );

      expect(seen['/web/session/destroy'], DeviceUserAgent.value);
      expect(seen['/web/session/destroy'], startsWith('MoboProject'));
    });

    test('DeviceUserAgentClient sets the header on any request', () async {
      String? seen;
      final client = DeviceUserAgentClient(
        MockClient((request) async {
          seen = request.headers['User-Agent'];
          return http.Response('{}', 200);
        }),
      );
      try {
        await client.get(
          Uri.parse('$url/web/login'),
          headers: {'User-Agent': 'Dart/3.11 (dart:io)'},
        );
      } finally {
        client.close();
      }

      expect(seen, DeviceUserAgent.value);
    });
  });
}
