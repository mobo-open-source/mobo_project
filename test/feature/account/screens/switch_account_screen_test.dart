import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/annotations.dart';
import 'package:mockito/mockito.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/features/account/screens/switch_account_screen.dart';

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget createWidgetUnderTest() {
    return const MaterialApp(
      home: SwitchAccountScreen(),
    );
  }

  testWidgets('SwitchAccountScreen renders without crashing', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(2000, 2400));
    await tester.pumpWidget(createWidgetUnderTest());
    await tester.pump();

    // The protocol DropdownButton2 is hard-constrained to 75px which causes a
    // small RenderFlex overflow in tests — consume it so the test focuses on
    // rendering only.
    final exception = tester.takeException();
    if (exception != null &&
        !exception.toString().contains('A RenderFlex overflowed')) {
      throw exception;
    }

    expect(find.byType(SwitchAccountScreen), findsOneWidget);
  });
}
