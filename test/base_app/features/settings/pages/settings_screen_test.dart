import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mobo_project/base_app/features/settings/pages/settings_screen.dart';
import 'package:mobo_project/base_app/features/settings/providers/settings_provider.dart';
import 'package:mobo_project/base_app/core/theme/theme_provider.dart';
import 'package:mobo_project/base_app/features/profile/providers/profile_provider.dart';

@GenerateNiceMocks([
  MockSpec<SettingsProvider>(),
  MockSpec<ThemeProvider>(),
  MockSpec<ProfileProvider>(),
])
import 'settings_screen_test.mocks.dart';

void main() {
  late MockSettingsProvider mockSettingsProvider;
  late MockThemeProvider mockThemeProvider;
  late MockProfileProvider mockProfileProvider;

  setUp(() {
    SharedPreferences.setMockInitialValues({});

    mockSettingsProvider = MockSettingsProvider();
    mockThemeProvider = MockThemeProvider();
    mockProfileProvider = MockProfileProvider();

    when(mockThemeProvider.themeMode).thenReturn(ThemeMode.light);
    when(mockThemeProvider.isDarkMode).thenReturn(false);
    when(mockSettingsProvider.isLoading).thenReturn(false);
    when(mockSettingsProvider.reduceMotion).thenReturn(false);
    when(mockSettingsProvider.selectedLanguage).thenReturn('en_US');
    when(mockSettingsProvider.selectedCurrency).thenReturn('USD');
    when(mockSettingsProvider.selectedTimezone).thenReturn('UTC');
    when(mockSettingsProvider.availableLanguages).thenReturn([]);
    when(mockSettingsProvider.availableCurrencies).thenReturn([]);
    when(mockSettingsProvider.availableTimezones).thenReturn([]);
    when(mockSettingsProvider.isLoadingLanguages).thenReturn(false);
    when(mockSettingsProvider.isLoadingCurrencies).thenReturn(false);
    when(mockSettingsProvider.isLoadingTimezones).thenReturn(false);
    when(mockSettingsProvider.initialize()).thenAnswer((_) async {});
  });

  Widget createWidgetUnderTest() {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<SettingsProvider>.value(value: mockSettingsProvider),
        ChangeNotifierProvider<ThemeProvider>.value(value: mockThemeProvider),
        ChangeNotifierProvider<ProfileProvider>.value(value: mockProfileProvider),
      ],
      child: const MaterialApp(
        home: SettingsScreen(),
      ),
    );
  }

  testWidgets('SettingsScreen shows all section headings', (WidgetTester tester) async {
    // Use a large screen so more content is visible without needing to scroll
    await tester.binding.setSurfaceSize(const Size(1080, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Security'), findsOneWidget);
    expect(find.text('Language & Region'), findsOneWidget);
    expect(find.text('Help & Support'), findsOneWidget);
    expect(find.text('About'), findsOneWidget);
  });

  testWidgets('SettingsScreen shows Dark Mode switch', (WidgetTester tester) async {
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text('Dark Mode'), findsOneWidget);
    expect(find.text('Light theme is active'), findsOneWidget);
  });
}
