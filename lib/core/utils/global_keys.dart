import 'package:flutter/material.dart';

/// Key for the root [Navigator], allowing navigation without a [BuildContext].
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
/// Key for the root [ScaffoldMessenger], allowing snackbars to be shown without a
/// [BuildContext].
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

/// True while the splash screen is showing, so app-wide overlays (such as the
/// floating timer chip) stay hidden there. Starts true because the splash is
/// the first screen; the splash clears it when it hands over to the app.
final ValueNotifier<bool> splashActive = ValueNotifier<bool>(true);
