import 'dart:io';

import 'package:carousel_slider/carousel_slider.dart';
import 'package:dots_indicator/dots_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mobo_project/core/routing/page_transition.dart';
import 'package:mobo_project/core/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'server_setup_screen.dart';

/// One page of the intro: a promo image and the feature it introduces.
class _Slide {
  const _Slide({
    required this.image,
    required this.title,
    required this.description,
  });

  final String image;
  final String title;
  final String description;
}

/// The iPhone or the Android version of a slide's picture, for the device the
/// app runs on.
String _platformImage({required String ios, required String android}) =>
    'assets/images/${Platform.isIOS ? ios : android}';

final List<_Slide> _slides = [
  _Slide(
    image: _platformImage(ios: '836.jpg', android: '826.jpg'),
    title: 'Your Projects,\nAt a Glance',
    description:
        'Follow your projects, open tasks, hours logged and weekly goal from one live dashboard',
  ),
  _Slide(
    image: _platformImage(ios: '834.jpg', android: '824.jpg'),
    title: 'Tasks, Organized\nYour Way',
    description:
        'Plan work on a kanban board and set priorities, assignees, deadlines and tags in a few taps',
  ),
  _Slide(
    image: _platformImage(ios: '835.jpg', android: '825.jpg'),
    title: 'Track Every Hour\nYou Work',
    description:
        'Log timesheets with a built-in timer, review hours by project and task, all synced with Odoo',
  ),
];

/// The intro carousel shown the first time the app is opened.
/// It is shown once per install: the "seen" flag lives in [SharedPreferences],
/// so clearing the app's data or reinstalling brings it back, while logging out
/// does not (logout only removes session keys). Tapping "Get Started" records
/// the flag and moves on to the server setup screen.
class GetStartedScreen extends StatefulWidget {
  const GetStartedScreen({super.key, this.onContinue});

  /// [SharedPreferences] key recording that the intro has been seen.
  static const String seenKey = 'hasSeenGetStarted';

  /// Called after the flag is saved, in place of the default navigation to
  /// [ServerSetupScreen]. Lets a test stand in for the next screen.
  final VoidCallback? onContinue;

  @override
  State<GetStartedScreen> createState() => _GetStartedScreenState();
}

class _GetStartedScreenState extends State<GetStartedScreen> {
  /// Status bar icons light, for the dimmed pictures. Only the icons: the
  /// navigation bar is left as the app has it.
  static const _lightStatusIcons = SystemUiOverlayStyle(
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
  );

  int _currentIndex = 0;
  Brightness _themeBrightness = Brightness.light;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _themeBrightness = Theme.of(context).brightness;
    // Decode the slides up front so autoplay never shows a blank page.
    for (final slide in _slides) {
      precacheImage(AssetImage(slide.image), context, onError: (_, __) {});
    }
  }

  @override
  void dispose() {
    // Flutter does not undo an AnnotatedRegion once it leaves the tree, so the
    // light icons would stay on the next screen. Hand the status bar back to
    // the icon colour the theme normally uses.
    final isDark = _themeBrightness == Brightness.dark;
    SystemChrome.setSystemUIOverlayStyle(
      SystemUiOverlayStyle(
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      ),
    );
    super.dispose();
  }

  Future<void> _getStarted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(GetStartedScreen.seenKey, true);
    if (!mounted) return;

    final onContinue = widget.onContinue;
    if (onContinue != null) {
      onContinue();
      return;
    }
    Navigator.of(
      context,
    ).pushReplacement(dynamicRoute(context, const ServerSetupScreen()));
  }

  @override
  Widget build(BuildContext context) {
    // The pictures are dimmed to near-black, so the status bar icons need to be
    // light while this screen is showing (see [dispose] for handing them back).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _lightStatusIcons,
      child: Scaffold(backgroundColor: Colors.black, body: _buildBody()),
    );
  }

  Widget _buildBody() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final isDesktop = width >= 1024;
        final isTablet = width >= 600 && !isDesktop;

        if (isDesktop) {
          return Row(
            children: [
              Expanded(
                flex: 5,
                child: _buildCarousel(height, width * 5 / 9, wide: true),
              ),
              Expanded(
                flex: 4,
                child: ColoredBox(
                  color: Colors.black,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.symmetric(
                        horizontal: width > 1400 ? 80 : 60,
                        vertical: 40,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 500),
                        child: _buildContent(isDesktop: true),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        if (isTablet) {
          return Column(
            children: [
              Expanded(
                flex: 55,
                child: _buildCarousel(height * 0.55, width, wide: true),
              ),
              Expanded(
                flex: 45,
                child: ColoredBox(
                  color: Colors.black,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 48,
                        vertical: 32,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 600),
                        child: _buildContent(isDesktop: false),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        final isSmallMobile = width < 400;
        return Stack(
          children: [
            _buildCarousel(height, width, wide: false),
            SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isSmallMobile ? 24 : 40,
                  vertical: isSmallMobile ? 20 : 40,
                ),
                child: Column(
                  children: [const Spacer(), _buildContent(isDesktop: false)],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The auto-playing image pager.
  ///
  /// The artwork is portrait on a flat brand-coloured background. On a phone it
  /// is fitted to the width and pinned to the top, so the empty strip under the
  /// phones carries the text. On wider layouts, fitting the width would crop
  /// most of the picture, so it is fitted to the height instead and centred; the
  /// brand-coloured box behind it fills the sides.
  Widget _buildCarousel(double height, double width, {required bool wide}) {
    return SizedBox(
      height: height,
      width: width,
      child: CarouselSlider(
        options: CarouselOptions(
          height: height,
          autoPlay: true,
          autoPlayInterval: const Duration(seconds: 4),
          enlargeCenterPage: false,
          viewportFraction: 1.0,
          onPageChanged: (index, reason) {
            setState(() => _currentIndex = index);
          },
        ),
        items: _slides.map((slide) {
          return Container(
            width: width,
            height: height,
            color: AppTheme.primaryColor,
            child: Stack(
              children: [
                if (wide)
                  Positioned.fill(
                    child: Image.asset(
                      slide.image,
                      fit: BoxFit.fitHeight,
                      excludeFromSemantics: true,
                    ),
                  )
                else
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Image.asset(
                      slide.image,
                      width: width,
                      fit: BoxFit.fitWidth,
                      alignment: Alignment.topCenter,
                      excludeFromSemantics: true,
                    ),
                  ),
                DecoratedBox(
                  position: DecorationPosition.background,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.3),
                        Colors.black.withValues(alpha: 0.6),
                      ],
                    ),
                  ),
                  child: const SizedBox.expand(),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildContent({required bool isDesktop}) {
    final slide = _slides[_currentIndex];
    final titleSize = isDesktop ? 24.0 : 28.0;
    final descSize = isDesktop ? 14.0 : 16.0;

    // The text sits on top of the pager. It ignores pointers so a swipe that
    // starts on it still turns the page; only the button takes touches.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        IgnorePointer(
          child: Text(
            slide.title,
            textAlign: TextAlign.center,
            style: GoogleFonts.dmSans(
              fontSize: titleSize,
              fontWeight: FontWeight.bold,
              color: Colors.white,
              height: 1.3,
              letterSpacing: -0.5,
              shadows: const [
                Shadow(
                  offset: Offset(0, 2),
                  blurRadius: 4,
                  color: Colors.black54,
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: isDesktop ? 10 : 15),
        IgnorePointer(
          child: Text(
            slide.description,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: descSize,
              color: Colors.white.withValues(alpha: 0.8),
              height: 1.6,
              letterSpacing: 0.1,
              shadows: const [
                Shadow(
                  offset: Offset(0, 1),
                  blurRadius: 2,
                  color: Colors.black54,
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: isDesktop ? 30 : 40),
        SizedBox(
          width: double.infinity,
          height: isDesktop ? 45 : 55,
          child: ElevatedButton(
            onPressed: _getStarted,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(4),
              ),
              elevation: 0,
            ),
            child: Text(
              'Get Started',
              style: GoogleFonts.inter(
                fontSize: isDesktop ? 18 : 17,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ),
        SizedBox(height: isDesktop ? 15 : 20),
        IgnorePointer(
          child: DotsIndicator(
            dotsCount: _slides.length,
            position: _currentIndex,
            decorator: DotsDecorator(
              activeColor: Colors.white,
              color: Colors.white.withValues(alpha: 0.4),
              size: Size.square(isDesktop ? 6.0 : 8.0),
              activeSize: Size(isDesktop ? 12.0 : 16.0, isDesktop ? 6.0 : 8.0),
              activeShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(5.0),
              ),
            ),
          ),
        ),
        SizedBox(height: isDesktop ? 10 : 20),
      ],
    );
  }
}
