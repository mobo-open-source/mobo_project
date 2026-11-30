import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mobo_project/main.dart';
import 'package:mobo_project/core/theme/theme_provider.dart';
import 'package:mobo_project/core/providers/main_navigation_provider.dart';
import 'package:mobo_project/features/project/provider/project_provider.dart';
import 'package:mobo_project/features/project/provider/task_provider.dart';
import 'package:mobo_project/features/timesheet/provider/timesheet_provider.dart';
import 'package:mobo_project/features/settings/providers/settings_provider.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/core/providers/logout_view_model.dart';
import 'package:mobo_project/core/services/session_service.dart';
import 'package:mobo_project/features/company/providers/company_provider.dart';

import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('Splash screen smoke test', (WidgetTester tester) async {
    // Provide minimal mock or real providers for the smoke test
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => MainNavigationProvider()),
          ChangeNotifierProvider(create: (_) => ProjectProvider()),
          ChangeNotifierProvider(create: (_) => TaskProvider()),
          ChangeNotifierProvider(create: (_) => TimesheetProvider()),
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => LogoutViewModel()),
          ChangeNotifierProvider<SessionService>.value(value: SessionService.instance),
          ChangeNotifierProvider(create: (_) => CompanyProvider()),
        ],
        child: const MyApp(),
      ),
    );

    // Verify that the splash screen (or initial screen) is visible
    expect(find.byType(MyApp), findsOneWidget);
    
    // Clear all anticipated timers (Splash: 3s, Dashboard: 3s)
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
