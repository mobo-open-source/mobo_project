import 'package:dots_indicator/dots_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/features/login/pages/get_started_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _firstTitle = 'Your Projects,\nAt a Glance';
const _secondTitle = 'Tasks, Organized\nYour Way';
const _thirdTitle = 'Track Every Hour\nYou Work';

Future<void> _pumpScreen(
  WidgetTester tester, {
  required Size size,
  VoidCallback? onContinue,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(home: GetStartedScreen(onContinue: onContinue)),
  );
  await tester.pump();
}

/// Disposes the screen so the carousel's autoplay timer is cancelled.
Future<void> _unmount(WidgetTester tester) =>
    tester.pumpWidget(const SizedBox.shrink());

int _activeDot(WidgetTester tester) =>
    tester.widget<DotsIndicator>(find.byType(DotsIndicator)).position;

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  /// Font lookups fail in the test environment because nothing is bundled;
  /// that is unrelated to the layout under test.
  void ignoreFontErrors(WidgetTester tester) {
    final exception = tester.takeException();
    if (exception != null && !exception.toString().contains('GoogleFonts')) {
      throw exception;
    }
  }

  group('GetStartedScreen', () {
    testWidgets('opens on the first feature with the first dot active', (
      tester,
    ) async {
      await _pumpScreen(tester, size: const Size(390, 844));

      expect(find.text(_firstTitle), findsOneWidget);
      expect(find.text('Get Started'), findsOneWidget);
      expect(find.byType(DotsIndicator), findsOneWidget);
      expect(_activeDot(tester), 0);

      ignoreFontErrors(tester);
      await _unmount(tester);
    });

    testWidgets('autoplay walks through all three features', (tester) async {
      await _pumpScreen(tester, size: const Size(390, 844));

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(find.text(_secondTitle), findsOneWidget);
      expect(_activeDot(tester), 1);

      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));
      expect(find.text(_thirdTitle), findsOneWidget);
      expect(_activeDot(tester), 2);

      ignoreFontErrors(tester);
      await _unmount(tester);
    });

    testWidgets('swiping moves to the next feature', (tester) async {
      await _pumpScreen(tester, size: const Size(390, 844));

      // Swipe on the picture, above the text block.
      await tester.drag(find.byType(PageView), const Offset(-300, 0));
      await tester.pumpAndSettle(const Duration(milliseconds: 100));

      expect(find.text(_secondTitle), findsOneWidget);
      expect(_activeDot(tester), 1);

      ignoreFontErrors(tester);
      await _unmount(tester);
    });

    testWidgets('Get Started records that the intro was seen', (tester) async {
      var continued = false;
      await _pumpScreen(
        tester,
        size: const Size(390, 844),
        onContinue: () => continued = true,
      );

      final before = await SharedPreferences.getInstance();
      expect(before.getBool(GetStartedScreen.seenKey), isNull);

      await tester.tap(find.text('Get Started'));
      await tester.pump();
      await tester.pump();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(GetStartedScreen.seenKey), isTrue);
      expect(continued, isTrue);

      ignoreFontErrors(tester);
      await _unmount(tester);
    });

    testWidgets('light status icons while showing, handed back on close', (
      tester,
    ) async {
      final styles = <Map<Object?, Object?>>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemChrome.setSystemUIOverlayStyle') {
            styles.add(call.arguments as Map<Object?, Object?>);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await _pumpScreen(tester, size: const Size(390, 844));
      await tester.pump();
      expect(styles, isNotEmpty);
      expect(styles.last['statusBarIconBrightness'], 'Brightness.light');

      ignoreFontErrors(tester);
      await _unmount(tester);
      await tester.pump();

      // The default (light) theme normally has dark icons.
      expect(styles.last['statusBarIconBrightness'], 'Brightness.dark');
    });

    for (final (name, size) in const [
      ('small phone', Size(320, 568)),
      ('phone', Size(390, 844)),
      ('short phone', Size(412, 640)),
      ('tablet', Size(820, 1180)),
      ('desktop', Size(1440, 900)),
    ]) {
      testWidgets('lays out without overflow on a $name', (tester) async {
        await _pumpScreen(tester, size: size);

        expect(find.text(_firstTitle), findsOneWidget);
        expect(find.text('Get Started'), findsOneWidget);
        ignoreFontErrors(tester);
        expect(tester.takeException(), isNull);

        await _unmount(tester);
      });
    }
  });
}
