import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/app/app_entry.dart';
import 'package:mobo_project/features/login/pages/get_started_screen.dart';
import 'package:mobo_project/features/login/pages/server_setup_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A signed-out launch decides between the intro and the server setup screen
/// from one stored flag, so a fresh install (or cleared data) sees the intro
/// and every later launch goes straight to sign-in.
void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  Future<void> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: AppEntry()));
    // `_checkAuthStatus` awaits SharedPreferences; let it finish.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
  }

  /// Font lookups fail in the test environment (nothing is bundled) and the
  /// sign-in screen may log unrelated errors; only the screen choice matters.
  void clearReportedErrors(WidgetTester tester) {
    while (tester.takeException() != null) {}
  }

  testWidgets('fresh install, signed out: shows the get started screen', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});

    await launch(tester);

    expect(find.byType(GetStartedScreen), findsOneWidget);
    expect(find.byType(ServerSetupScreen), findsNothing);

    clearReportedErrors(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('intro already seen, signed out: goes straight to sign-in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({GetStartedScreen.seenKey: true});

    await launch(tester);

    expect(find.byType(GetStartedScreen), findsNothing);
    expect(find.byType(ServerSetupScreen), findsOneWidget);

    clearReportedErrors(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('clearing app data brings the intro back', (tester) async {
    SharedPreferences.setMockInitialValues({GetStartedScreen.seenKey: true});
    // What Android's "Clear data" does to the app's preferences.
    await (await SharedPreferences.getInstance()).clear();

    await launch(tester);

    expect(find.byType(GetStartedScreen), findsOneWidget);

    clearReportedErrors(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
