import 'package:flutter/material.dart';
import 'package:mobo_project/core/providers/logout_view_model.dart';
import 'package:mobo_project/core/providers/network_provider.dart';
import 'package:mobo_project/core/services/connectivity_service.dart';
import 'package:mobo_project/core/services/device_user_agent.dart';
import 'package:mobo_project/core/services/hive_service.dart';
import 'package:mobo_project/core/services/session_expiry_handler.dart';
import 'package:mobo_project/core/services/session_service.dart';
import 'package:mobo_project/core/shared/widgets/connectivity_listener_widget.dart';
import 'package:mobo_project/core/shared/widgets/global_timer_banner.dart';
import 'package:mobo_project/core/theme/theme_provider.dart';
import 'package:mobo_project/features/company/providers/company_provider.dart';
import 'package:mobo_project/features/login/pages/credentials_screen.dart';
import 'package:mobo_project/features/profile/providers/profile_provider.dart';
import 'package:mobo_project/features/settings/providers/settings_provider.dart';
import 'package:mobo_project/core/theme/app_theme.dart';
import 'package:mobo_project/core/utils/global_keys.dart';
import 'package:mobo_project/core/screens/splashscreen.dart';
import 'package:mobo_project/core/providers/main_navigation_provider.dart';
import 'package:mobo_project/features/project/provider/project_provider.dart';
import 'package:provider/provider.dart';
import 'features/project/provider/task_provider.dart';
import 'features/timesheet/provider/timesheet_provider.dart';

/// Observes route changes app-wide so screens can subscribe as a `RouteAware`
/// (for example to refresh when a covering route is popped).
final RouteObserver<ModalRoute<void>> routeObserver = RouteObserver<ModalRoute<void>>();

/// App entry point: starts connectivity monitoring, session-expiry handling and
/// local storage (Hive), then runs [MyApp] under the global providers.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Before the first request, so Odoo's Devices list names this phone.
  await DeviceUserAgent.init();
  // Start connectivity monitoring as early as possible so the first probe
  // completes before any screen attempts a network call.
  ConnectivityService.instance.startMonitoring();
  SessionExpiryHandler.init();
  await HiveService.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => MainNavigationProvider()),
        // NetworkProvider exposes isOnline / isServerReachable to the widget tree.
        ChangeNotifierProvider(create: (_) => NetworkProvider()),
        ChangeNotifierProvider(create: (_) => ProjectProvider()),
        ChangeNotifierProvider(create: (_) => TaskProvider()),
        ChangeNotifierProvider(create: (_) {
          final p = TimesheetProvider();
          p.initialize();
          return p;
        }),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) {
          final p = ProfileProvider();
          p.initialize();
          return p;
        }),
        ChangeNotifierProvider(create: (_) => LogoutViewModel()),
        ChangeNotifierProvider<SessionService>.value(
          value: SessionService.instance,
        ),
        ChangeNotifierProvider(
          create: (_) {
            final p = CompanyProvider();
            p.initialize();
            return p;
          },
        ),
      ],
      child: const MyApp(),
    ),
  );
}

/// Root widget. Builds the [MaterialApp] with the light/dark themes driven by
/// [ThemeProvider], the global navigator and messenger keys, the connectivity
/// listener and the floating timer banner, and starts on [SplashScreen].
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<ThemeProvider>(
      builder: (context, provider, child) {
        return MaterialApp(
          navigatorKey: navigatorKey,
          scaffoldMessengerKey: scaffoldMessengerKey,
          navigatorObservers: [routeObserver],
          debugShowCheckedModeBanner: false,
          title: 'Mobo Project App',
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: provider.themeMode,
          home: const SplashScreen(),
          builder: (context, child) {
            return ConnectivityListenerWidget(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  FocusManager.instance.primaryFocus?.unfocus();
                },
                child: GlobalTimerBanner(child: child!),
              ),
            );
          },
          onGenerateRoute: (settings) {
            if (settings.name == '/login') {
              final args = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                builder: (_) => CredentialsScreen(
                  url: (args?['url'] ?? '') as String,
                  database: (args?['database'] ?? '') as String,
                ),
              );
            }
            return null;
          },
        );
      },
    );
  }
}
